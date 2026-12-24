import assert from 'node:assert/strict';
import { test } from 'node:test';
import { App } from 'aws-cdk-lib';
import { Match, Template } from 'aws-cdk-lib/assertions';
import { RagStack } from './rag-stack.ts';

function synth(certificateArn?: string): Template {
  return Template.fromStack(
    new RagStack(new App(), 'test', {
      env: { region: 'us-east-1' },
      imageTag: '1a2b3c4',
      openAiSecretArn: 'arn:aws:secretsmanager:us-east-1:123456789012:secret:rag-api-openai-AbCdEf',
      allowedCidrs: ['203.0.113.7/32'],
      certificateArn,
    }),
  );
}

test('only the allowed range reaches the load balancer', () => {
  const groups = Object.values(synth().findResources('AWS::EC2::SecurityGroup'));
  const open = groups.flatMap((g) => g.Properties.SecurityGroupIngress ?? []).map((r) => r.CidrIp);
  assert.deepEqual([...new Set(open)], ['203.0.113.7/32']);
});

test('tasks are private, read-only and get the key from Secrets Manager', () => {
  const template = synth();
  template.hasResourceProperties('AWS::ECS::Service', {
    DesiredCount: Match.absent(),
    NetworkConfiguration: { AwsvpcConfiguration: { AssignPublicIp: 'DISABLED' } },
  });
  template.hasResourceProperties('AWS::ECS::TaskDefinition', {
    ContainerDefinitions: [
      Match.objectLike({ ReadonlyRootFilesystem: true, Secrets: [Match.objectLike({ Name: 'OPENAI_API_KEY' })] }),
    ],
  });
});

test('a certificate adds HTTPS and redirects HTTP', () => {
  synth().resourceCountIs('AWS::ElasticLoadBalancingV2::Listener', 1);
  const https = synth('arn:aws:acm:us-east-1:123456789012:certificate/11111111-2222-3333-4444-555555555555');
  https.resourceCountIs('AWS::ElasticLoadBalancingV2::Listener', 2);
  https.hasResourceProperties('AWS::ElasticLoadBalancingV2::Listener', {
    Port: 80,
    DefaultActions: [Match.objectLike({ Type: 'redirect' })],
  });
});
