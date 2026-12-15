# Mini Cloud en AWS

> 🚧 **En desarrollo.** Hecho: cuenta protegida y red creada con Terraform. Siguiente: cortafuegos, máquinas y clúster.

Versión en AWS de [Mini Cloud](https://github.com/Gilianym/mini-cloud-lab), mi plataforma Kubernetes casera sobre Proxmox. La idea es repetir el mismo proyecto en un proveedor cloud para aprender cómo se trabaja con AWS: cuentas, permisos, redes y costes.

## Estado

| Fase | Qué incluye | Estado |
|---|---|---|
| Sprint 0: cuenta segura | MFA en la cuenta root, usuario IAM de trabajo, aviso de gasto, AWS CLI y clave SSH generada en local | ✅ |
| Sprint 1: red | VPC, subnet pública, Internet Gateway y tabla de rutas con Terraform | ✅ |
| Sprint 1: cortafuegos | Security Group: SSH solo desde mi IP y tráfico interno entre nodos | ⬜ |
| Sprint 1: máquinas | 3 instancias EC2 (1 control plane y 2 workers) | ⬜ |
| Configuración y clúster | Ansible y k3s, reutilizando lo hecho en Mini Cloud | ⬜ |

## Arquitectura (objetivo)

```text
                         Internet
                            │
                   ┌────────┴─────────┐
                   │ Internet Gateway │
                   └────────┬─────────┘
┌──────────── VPC 10.0.0.0/16 (eu-north-1) ─────────────┐
│  ┌──────── Subnet pública 10.0.1.0/24 ─────────────┐  │
│  │   cp  → control plane (k3s server)              │  │
│  │   w1  → worker (Ingress)                        │  │
│  │   w2  → worker (base de datos)                  │  │
│  └─────────────────────────────────────────────────┘  │
└───────────────────────────────────────────────────────┘
```

| En Proxmox (casa) | En AWS |
|---|---|
| Red de casa | VPC |
| Segmento de red | Subnet |
| Salida a internet del router | Internet Gateway |
| Firewall `ufw` | Security Groups |
| Máquinas virtuales | Instancias EC2 |

## Decisiones

- **Asegurar la cuenta antes de crear nada:** MFA en root y un usuario IAM para el día a día.
- **Subnet pública sin NAT Gateway:** el NAT cuesta unos 30 USD al mes; la seguridad la darán los Security Groups.
- **Ningún secreto en el repositorio:** las credenciales viven en `~/.aws/credentials` y el estado de Terraform no se versiona.

## Lo más interesante hasta ahora

Al crear la VPC, AWS devolvía `UnauthorizedOperation` aunque el usuario tenía `AdministratorAccess`. La causa era una **Service Control Policy** de la organización que solo permite trabajar en `eu-north-1`. Un *deny* explícito de una SCP gana siempre a los permisos de IAM. El diagnóstico completo está en la documentación.

## Uso

```powershell
cd terraform
terraform init
terraform plan
terraform apply

# Para no gastar cuando no se usa
terraform destroy
```

## Documentación

[docs/documentation.md](docs/documentation.md): pasos, decisiones y problemas encontrados con su solución.
