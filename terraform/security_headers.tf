# Reuse AWS's built-in Managed-SecurityHeadersPolicy to avoid hitting the
# AWS account quota of 20 custom CloudFront Response Headers Policies.
data "aws_cloudfront_response_headers_policy" "security_headers" {
  name = "Managed-SecurityHeadersPolicy"
}
