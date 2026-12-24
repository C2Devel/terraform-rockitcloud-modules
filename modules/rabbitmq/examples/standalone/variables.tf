variable "region" {
  description = "K2 region containing the existing network."
  type        = string
}

variable "instance_type" {
  description = "K2 instance type available for RabbitMQ in the selected zone."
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

variable "subnet_id" {
  description = "ID of the existing subnet for the standalone RabbitMQ node."
  type        = string
  nullable    = false
}
