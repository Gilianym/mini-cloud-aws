output "ips_publicas" {
  value = { for nombre, nodo in aws_instance.nodo : nombre => nodo.public_ip }
}

output "ips_privadas" {
  value = { for nombre, nodo in aws_instance.nodo : nombre => nodo.private_ip }
}