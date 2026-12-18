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

variable "network_interface_ids" {
  description = "Six free ENIs, two per availability zone across three zones in the service VPC."
  type        = list(string)
}
