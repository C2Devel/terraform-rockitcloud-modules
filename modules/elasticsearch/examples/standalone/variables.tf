variable "region" {
  description = "K2 region containing the existing network."
  type        = string
}

variable "instance_type" {
  description = "K2 instance type available for Elasticsearch in the selected zones."
  type        = string
}

variable "security_group_ids" {
  description = "Existing security groups in the service VPC allowing clients to reach TCP/9200."
  type        = list(string)
}

variable "ssh_key_name" {
  description = "Optional name of an existing K2 SSH key pair."
  type        = string
  default     = null
}

variable "elasticsearch_password" {
  description = "Password for Elasticsearch."
  type        = string
  sensitive   = true
  nullable    = false
}

variable "subnet_id" {
  description = "ID of the existing subnet for the standalone node."
  type        = string
}
