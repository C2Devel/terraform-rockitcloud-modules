variable "region" {
  description = "K2 region containing the existing network."
  type        = string
}

variable "instance_type" {
  description = "K2 instance type available for Elasticsearch in the selected zones."
  type        = string
}

variable "security_group_ids" {
  description = "Existing security groups in the service VPC allowing clients to reach TCP/9200 for Elasticsearch and TCP/5601 for Kibana."
  type        = list(string)
}

variable "ssh_key_name" {
  description = "Optional name of an existing K2 SSH key pair."
  type        = string
  default     = null
}

variable "elasticsearch_password" {
  description = "Password for Elasticsearch and Kibana when enabled."
  type        = string
  sensitive   = true
  nullable    = false
}

variable "node_count" {
  description = "Number of Elasticsearch nodes, from 3 to 9. Defaults to three."
  type        = number
  default     = null
}

variable "subnet_ids" {
  description = "One existing subnet or three subnets in distinct availability zones where K2 creates the service network interfaces."
  type        = list(string)
}
