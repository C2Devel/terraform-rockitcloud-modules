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

variable "subnet_ids" {
  description = "IDs of three existing subnets in distinct availability zones of the same VPC."
  type        = list(string)

  validation {
    condition     = length(var.subnet_ids) == 3
    error_message = "Provide exactly three subnet IDs for this example."
  }
}

variable "node_count" {
  description = "Number of database nodes, from 3 to 6."
  type        = number
  default     = 3
}

variable "replication_mode" {
  description = "K2 replication mode: asynchronous, synchronous, or synchronous_strict."
  type        = string
  default     = "synchronous"
}
