import { CfnOutput, Duration, RemovalPolicy, Stack, type StackProps } from 'aws-cdk-lib';
import * as acm from 'aws-cdk-lib/aws-certificatemanager';
import * as ec2 from 'aws-cdk-lib/aws-ec2';
import * as ecr from 'aws-cdk-lib/aws-ecr';
import * as ecs from 'aws-cdk-lib/aws-ecs';
import { ApplicationLoadBalancedFargateService } from 'aws-cdk-lib/aws-ecs-patterns';
import * as elb from 'aws-cdk-lib/aws-elasticloadbalancingv2';
import * as logs from 'aws-cdk-lib/aws-logs';
import * as s3 from 'aws-cdk-lib/aws-s3';
import { Secret } from 'aws-cdk-lib/aws-secretsmanager';
import type { Construct } from 'constructs';

const PORT = 8000;

export interface RagStackProps extends StackProps {
  /** Tag of the image in the rag-api ECR repository (output of make image). */
  imageTag: string;
  /** Secret that holds the OpenAI API key (output of terraform/bootstrap). */
  openAiSecretArn: string;
  /** IPv4 ranges that may call the API. Every question costs OpenAI credit. */
  allowedCidrs: string[];
  /** ACM certificate for HTTPS. Leave out to serve HTTP only. */
  certificateArn?: string;
}

/** The same stack as terraform/ and cloudformation/, built from CDK constructs. */
export class RagStack extends Stack {
  constructor(scope: Construct, id: string, props: RagStackProps) {
    super(scope, id, props);

    // --- Network
    const vpc = new ec2.Vpc(this, 'Vpc', {
      ipAddresses: ec2.IpAddresses.cidr('10.32.0.0/16'),
      maxAzs: 2,
      natGateways: 1,
      subnetConfiguration: [
        { name: 'public', subnetType: ec2.SubnetType.PUBLIC, cidrMask: 24, mapPublicIpOnLaunch: false },
        { name: 'app', subnetType: ec2.SubnetType.PRIVATE_WITH_EGRESS, cidrMask: 24 },
      ],
      // ECR stores image layers in S3. This free endpoint keeps those pulls off the NAT gateway.
      gatewayEndpoints: { S3: { service: ec2.GatewayVpcEndpointAwsService.S3 } },
    });
    vpc.addFlowLog('Rejected', {
      trafficType: ec2.FlowLogTrafficType.REJECT,
      destination: ec2.FlowLogDestination.toCloudWatchLogs(this.logGroup('FlowLogs')),
    });

    const taskGroup = new ec2.SecurityGroup(this, 'Tasks', {
      vpc,
      description: 'Fargate tasks: HTTP from the load balancer only',
      allowAllOutbound: false,
    });
    taskGroup.addEgressRule(ec2.Peer.anyIpv4(), ec2.Port.HTTPS, 'OpenAI, ECR, Secrets Manager, CloudWatch Logs');

    // --- Task. CDK creates the execution role and grants it this image, log group and secret.
    const taskDefinition = new ecs.FargateTaskDefinition(this, 'Task', {
      cpu: 1024,
      memoryLimitMiB: 4096,
      runtimePlatform: {
        cpuArchitecture: ecs.CpuArchitecture.ARM64,
        operatingSystemFamily: ecs.OperatingSystemFamily.LINUX,
      },
      volumes: [{ name: 'tmp' }],
    });
    const repository = ecr.Repository.fromRepositoryName(this, 'Repository', 'rag-api');
    const container = taskDefinition.addContainer('app', {
      image: ecs.ContainerImage.fromEcrRepository(repository, props.imageTag),
      portMappings: [{ containerPort: PORT }],
      readonlyRootFilesystem: true,
      secrets: {
        OPENAI_API_KEY: ecs.Secret.fromSecretsManager(
          Secret.fromSecretCompleteArn(this, 'OpenAiKey', props.openAiSecretArn),
        ),
      },
      logging: ecs.LogDrivers.awsLogs({ logGroup: this.logGroup('AppLogs'), streamPrefix: 'app' }),
    });
    container.addMountPoints({ sourceVolume: 'tmp', containerPath: '/tmp', readOnly: false });

    // --- Load balancer and service
    const certificate = props.certificateArn
      ? acm.Certificate.fromCertificateArn(this, 'Certificate', props.certificateArn)
      : undefined;
    const api = new ApplicationLoadBalancedFargateService(this, 'Api', {
      cluster: new ecs.Cluster(this, 'Cluster', { vpc, containerInsightsV2: ecs.ContainerInsights.ENABLED }),
      taskDefinition,
      securityGroups: [taskGroup],
      openListener: false,
      certificate,
      redirectHTTP: certificate !== undefined,
      sslPolicy: certificate && elb.SslPolicy.RECOMMENDED_TLS,
      // An answer takes several OpenAI calls, so allow more than the default 60 seconds.
      idleTimeout: Duration.seconds(120),
      // Startup embeds the reports and loads the reranker before /health answers.
      healthCheckGracePeriod: Duration.seconds(180),
      circuitBreaker: { rollback: true },
      minHealthyPercent: 100,
    });
    for (const cidr of props.allowedCidrs) {
      api.loadBalancer.connections.allowFrom(ec2.Peer.ipv4(cidr), ec2.Port.HTTP, 'HTTP from an allowed range');
      api.loadBalancer.connections.allowFrom(ec2.Peer.ipv4(cidr), ec2.Port.HTTPS, 'HTTPS from an allowed range');
    }
    api.loadBalancer.setAttribute('routing.http.drop_invalid_header_fields.enabled', 'true');
    api.loadBalancer.logAccessLogs(
      // Retained on delete: CloudFormation cannot delete a bucket that holds logs.
      new s3.Bucket(this, 'AccessLogs', {
        blockPublicAccess: s3.BlockPublicAccess.BLOCK_ALL,
        encryption: s3.BucketEncryption.S3_MANAGED,
        enforceSSL: true,
        versioned: true,
        lifecycleRules: [
          { expiration: Duration.days(90), noncurrentVersionExpiration: Duration.days(30) },
        ],
      }),
      'alb',
    );
    api.targetGroup.setAttribute('deregistration_delay.timeout_seconds', '30');
    api.targetGroup.configureHealthCheck({
      path: '/health',
      interval: Duration.seconds(15),
      timeout: Duration.seconds(5),
      healthyThresholdCount: 2,
      unhealthyThresholdCount: 3,
    });

    // --- Auto scaling
    const scaling = api.service.autoScaleTaskCount({ minCapacity: 2, maxCapacity: 4 });
    scaling.scaleOnCpuUtilization('Cpu', { targetUtilizationPercent: 60 });
    // Tasks spend most of a request waiting on OpenAI, so CPU alone would scale too late.
    scaling.scaleOnRequestCount('Requests', { requestsPerTarget: 60, targetGroup: api.targetGroup });

    new CfnOutput(this, 'ClusterName', { value: api.cluster.clusterName });
    new CfnOutput(this, 'ServiceName', { value: api.service.serviceName });
  }

  private logGroup(id: string): logs.LogGroup {
    return new logs.LogGroup(this, id, {
      retention: logs.RetentionDays.ONE_YEAR,
      removalPolicy: RemovalPolicy.DESTROY,
    });
  }
}
