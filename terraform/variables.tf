variable "mi_ip" {
  description = "IP pública, acesso SSH y k3s"
  type        = string
}

variable "clave_publica_ssh" {
  description = "Ruta a la clave pública SSH que se instalará en los nodos"
  type        = string
}