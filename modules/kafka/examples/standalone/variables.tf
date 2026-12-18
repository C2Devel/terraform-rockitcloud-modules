variable "region" {
  description = "K2 region containing the existing network."
  type        = string
}

variable "instance_type" {
  description = "K2 broker instance type available in all selected zones."
  type        = string
}

variable "security_group_ids" {
  description = "Existing security groups in the service VPC allowing Kafka client traffic on TCP/9092."
  type        = list(string)
}

variable "ssh_key_name" {
  description = "Optional name of an existing K2 SSH key pair."
  type        = string
  default     = null
}

variable "subnet_id" {
  description = "ID of the existing subnet for the standalone node."
  type        = string
}
