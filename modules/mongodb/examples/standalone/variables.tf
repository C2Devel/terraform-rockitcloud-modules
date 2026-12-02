variable "region" {
  description = "K2 region containing the existing network."
  type        = string
}

variable "instance_type" {
  description = "K2 instance type available for MongoDB in the selected region."
  type        = string
}

variable "subnet_id" {
  description = "ID of the existing subnet for the MongoDB node."
  type        = string
}

variable "security_group_ids" {
  description = "Existing security groups in the subnet's VPC allowing clients to reach TCP/27017."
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
