variable "region" {
  description = "K2 Cloud region."
  type        = string
}

variable "instance_type" {
  description = "Instance type available in the selected availability zones."
  type        = string
}

variable "security_group_ids" {
  description = "Existing security groups in the service VPC."
  type        = list(string)
}

variable "ssh_key_name" {
  description = "Name of an existing SSH key pair for node access."
  type        = string
}

variable "redis_password" {
  description = "Password for Redis clients."
  type        = string
  sensitive   = true
  nullable    = false
}

variable "subnet_ids" {
  description = "Three existing subnets, one per availability zone in the same VPC."
  type        = list(string)

  validation {
    condition     = length(var.subnet_ids) == 3
    error_message = "Provide three subnets for this multi-zone example."
  }
}

variable "prometheus_id" {
  description = "Optional ID of a Prometheus service in the Redis project and VPC."
  type        = string
  default     = null
}

variable "elk_id" {
  description = "Optional ID of an ELK service in the Redis project and VPC."
  type        = string
  default     = null
}
