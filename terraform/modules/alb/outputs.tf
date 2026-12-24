output "dns_name" {
  description = "DNS name of the load balancer"
  value       = aws_lb.this.dns_name
}

output "target_group_arn" {
  description = "Target group the tasks register with"
  value       = aws_lb_target_group.app.arn
}

output "request_count_label" {
  description = "ALB and target group label that request-count scaling needs"
  value       = "${aws_lb.this.arn_suffix}/${aws_lb_target_group.app.arn_suffix}"
}

output "http_listener_arn" {
  description = "HTTP listener; the ECS service waits for it"
  value       = aws_lb_listener.http.arn
}

output "https_enabled" {
  description = "Whether the HTTPS listener exists"
  value       = length(aws_lb_listener.https) == 1
}
