variable "region" {
  description = "K2 Cloud region."
  type        = string
}

variable "instance_type" {
  description = "Instance type available in the selected availability zones."
  type        = string
}

variable "security_group_ids" {
  description = "Existing security group IDs in the same VPC as the selected network."
  type        = list(string)
}

variable "ssh_key_name" {
  description = "Name of an existing SSH key pair for node access."
  type        = string
}

variable "database_password" {
  description = "Password for the PostgreSQL database owner."
  type        = string
  sensitive   = true
}

variable "subnet_id" {
  description = "ID of the existing subnet for the PostgreSQL node."
  type        = string
}
