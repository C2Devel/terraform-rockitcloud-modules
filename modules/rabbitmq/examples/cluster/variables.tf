variable "region" {
  description = "K2 region containing the existing network."
  type        = string
}

variable "instance_type" {
  description = "K2 instance type available for RabbitMQ in the selected zones."
  type        = string
}

variable "security_group_ids" {
  description = "Existing security groups in the broker VPC allowing AMQP clients on TCP 5672 and administrators on TCP 15672."
  type        = list(string)
}

variable "ssh_key_name" {
  description = "Optional name of an existing K2 SSH key pair."
  type        = string
  default     = null
}

variable "rabbitmq_password" {
  description = "Password for the RabbitMQ admin account."
  type        = string
  sensitive   = true
  nullable    = false
}

variable "node_count" {
  description = "Number of RabbitMQ master nodes. Changing this value replaces the broker."
  type        = number
  default     = 3
  nullable    = false

  validation {
    condition     = contains(range(3, 10), var.node_count)
    error_message = "Set node_count to an integer from 3 to 9 for this cluster example."
  }
}

variable "subnet_ids" {
  description = "One existing subnet or three subnets in distinct availability zones of the same VPC."
  type        = list(string)
  nullable    = false
}
