# Terraform variables — rendered from the conf.d/g4sp4rz1nh0_provision.conf provision
# section by `g4sp4rz1nh0-docker --provision <plan|apply|destroy|output>`
# (TF_VAR_* environment variables). Defaults match the conf defaults so the
# files also work standalone with `terraform apply`.

variable "server_name" {
  description = "Prefix for the VPS names (node N = <prefix>-N)"
  type        = string
  default     = "g4sp4rz1nh0"
}

variable "server_count" {
  description = "Number of VPS nodes to create (one g4sp4rz1nh0 node each)"
  type        = number
  default     = 2
}

variable "location" {
  description = "Hetzner Cloud location (fsn1, nbg1, hel1, ash, hil, sin)"
  type        = string
  default     = "fsn1"
}

variable "server_type" {
  description = "Hetzner Cloud server type (cheap: cx22)"
  type        = string
  default     = "cx22"
}

variable "image" {
  description = "OS image (Debian/Ubuntu with cloud-init + ssh key support)"
  type        = string
  default     = "debian-12"
}

variable "ssh_key_name" {
  description = "Name of an SSH key already registered in Hetzner Cloud"
  type        = string
  default     = ""
}

variable "allowed_ssh_cidrs" {
  description = "Comma-separated CIDRs allowed to reach TCP/22 on the VPS"
  type        = string
  default     = "0.0.0.0/0"
}

variable "label_scope" {
  description = "Label applied to every resource"
  type        = string
  default     = "g4sp4rz1nh0"
}
