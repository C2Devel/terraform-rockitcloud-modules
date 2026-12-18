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

variable "coordinator_instance_type" {
  description = "K2 instance type for the three dedicated coordinators."
  type        = string
}

variable "subnet_ids" {
  description = "One existing subnet or three subnets in distinct zones. Omit when using existing ENIs."
  type        = list(string)
  default     = []
}

variable "network_interface_ids" {
  description = "Available ENIs, one per broker and dedicated coordinator. Omit when using subnets."
  type        = list(string)
  default     = []
}

variable "broker_count" {
  description = "Number of brokers, from 3 to 9. Defaults to three for subnet placement, or the number of supplied ENIs minus three."
  type        = number
  default     = null
}
