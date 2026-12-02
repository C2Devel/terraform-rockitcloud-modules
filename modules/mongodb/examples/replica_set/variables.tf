variable "region" {
  description = "K2 region containing the existing network."
  type        = string
}

variable "instance_type" {
  description = "K2 instance type available for MongoDB in the selected region."
  type        = string
}

variable "node_count" {
  description = "Number of MongoDB data nodes. Set to 3, 4, 5, or 6."
  type        = number
  default     = 3
  nullable    = false
}

variable "subnet_ids" {
  description = "One existing subnet, or three subnets in distinct availability zones."
  type        = list(string)
}

variable "security_group_ids" {
  description = "Existing security group IDs allowing the application to reach TCP/27017."
  type        = list(string)
}

variable "ssh_key_name" {
  description = "Optional name of an existing K2 SSH key pair."
  type        = string
  default     = null
}

variable "backup_bucket" {
  description = "Existing bucket for MongoDB backups."
  type        = string
}

variable "backup_user_login" {
  description = "Login of the K2 project user authorized to write backups."
  type        = string
}

variable "orders_app_password" {
  description = "MongoDB password for orders_app."
  type        = string
  sensitive   = true
}
