import { App, Tags } from 'aws-cdk-lib';
import { RagStack } from './rag-stack.ts';

const app = new App();

function required(name: string): string {
  const value = app.node.tryGetContext(name);
  if (!value) throw new Error(`Missing context value: pass -c ${name}=...`);
  return value;
}

const stack = new RagStack(app, 'rag-api-cdk', {
  // The region must be known at synth time for load balancer access logs.
  env: { region: process.env.CDK_DEFAULT_REGION ?? 'us-east-1' },
  imageTag: required('imageTag'),
  openAiSecretArn: required('openAiSecretArn'),
  allowedCidrs: required('allowedCidrs').split(','),
  certificateArn: app.node.tryGetContext('certificateArn'),
});

Tags.of(stack).add('Project', 'rag-api');
Tags.of(stack).add('ManagedBy', 'cdk');
