
variable "project" {
  description = "Project name prefix"
  type        = string
}

variable "region" {
  description = "AWS region"
  type        = string
}

variable "instance_arch" {
  description = "cpu architecture: amd64 or arm64"
  type        = string
  validation {
    condition     = contains(["amd64", "arm64"], var.instance_arch)
    error_message = "instance_arch must be amd64 or arm64"
  }
}

# Instance types sized to the tutorial's min requirements
variable "types" {
  description = "Map of instance types per role"
  type = object({
    jumpbox = string
    server  = string
    worker  = string
  })
}
