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

variable "subnet_ids" {
  description = "One existing subnet or three subnets in distinct availability zones."
  type        = list(string)
}

variable "broker_count" {
  description = "Number of combined broker/coordinator nodes, from 3 to 9."
  type        = number
  default     = 3
  nullable    = false

  validation {
    condition     = contains(range(3, 10), var.broker_count)
    error_message = "The combined HA example requires an integer broker_count from 3 to 9."
  }
}
