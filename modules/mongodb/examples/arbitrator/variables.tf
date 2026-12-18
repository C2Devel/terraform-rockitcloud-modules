variable "region" {
  description = "K2 region containing the existing network."
  type        = string
}

variable "instance_type" {
  description = "K2 instance type available for MongoDB in the selected availability zones."
  type        = string
}

variable "network_interface_ids" {
  description = "IDs of three free interfaces in the same VPC for the two data nodes and the arbitrator."
  type        = list(string)
}

variable "security_group_ids" {
  description = "Existing security groups in the interfaces' VPC allowing clients to reach TCP/27017."
  type        = list(string)
}

variable "ssh_key_name" {
  description = "Optional name of an existing K2 SSH key pair."
  type        = string
  default     = null
}

variable "orders_app_password" {
  description = "MongoDB password for orders_app."
  type        = string
  sensitive   = true
}
