variable "region" {
  description = "K2 Cloud region."
  type        = string
  default     = "ru-msk"
}

variable "cluster_api_access_cidrs" {
  description = "Trusted CIDRs allowed to reach the Kubernetes API."
  type        = list(string)
}
