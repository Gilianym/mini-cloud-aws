# Mini Cloud en AWS — Documentación técnica

> Este documento recoge **lo que se ha construido realmente** en la versión AWS del proyecto, cómo reproducirlo y **los problemas encontrados por el camino con su solución**.

# Sprint 0 — Fundaciones AWS (bitácora técnica)

## Objetivo

Dejar la cuenta **segura y controlada antes de crear ningún recurso**. La idea: lo primero no son las máquinas, sino proteger la cuenta y evitar sustos en la factura.

## Estado del Sprint 0

| Objetivo | Solución | Estado |
|---|---|---|
| Proteger la cuenta root | MFA con app de autenticación | ✅ |
| Control de costes | AWS Budget mensual con alertas por email | ✅ |
| No usar root en el día a día | Usuario IAM de trabajo | ✅ |
| Credenciales para herramientas | Access keys del usuario IAM | ✅ |
| Hablar con AWS desde la terminal | AWS CLI v2 configurada | ✅ |
| Acceso a las futuras máquinas | Par de claves SSH generado en local | ✅ |

## Paso 1 — MFA en la cuenta root

La cuenta **root** (la del email de registro) tiene poder absoluto sobre todo. Se le activó **MFA** (*Security credentials → Assign MFA device → Authenticator app*): aunque alguien robe la contraseña, no puede entrar sin el código del móvil.

## Paso 2 — Budget de aviso

Se creó un **AWS Budget** de coste mensual (~5 USD) con alerta por email al **80 %** del gasto real.

> En AWS el riesgo no es lo que creas a propósito, sino **lo que te dejas encendido** (una instancia, una IP elástica, un NAT Gateway). El Budget no impide gastar, pero **avisa a tiempo**.

## Paso 3 — Usuario IAM de trabajo

Se creó un usuario IAM con la política `AdministratorAccess` para el trabajo diario. El root queda guardado y solo se usa para tareas muy concretas.

- Principio aplicado: **mínimo privilegio y separación de identidades**. Si se compromete el usuario de trabajo, el daño es menor que si se compromete el root.
- En un proyecto de aprendizaje `AdministratorAccess` es aceptable; en producción se darían solo los permisos necesarios.
- No se activó acceso a consola para este usuario: solo se necesita como identidad para Terraform y la CLI.

## Paso 4 — Access keys

Se generaron **access keys** para el usuario IAM (caso de uso *Command Line Interface*). Son el "usuario + contraseña" con el que Terraform y la CLI hablan con AWS.

- La *secret access key* **solo se muestra una vez**: se descargó el `.csv` y se guardó en un sitio privado.
- **Nunca** se pegan en el código, en el chat ni en GitHub.

## Paso 5 — AWS CLI

```powershell
aws --version                   # aws-cli/2.x
aws configure                   # access key, secret key, región, formato json
aws sts get-caller-identity     # comprobar con qué identidad estás conectada
```

`get-caller-identity` confirma que la CLI usa el **usuario IAM** (`...:user/<usuario>`) y no el root. Las credenciales quedan en `~/.aws/credentials`, **solo en el equipo local**.

## Paso 6 — Par de claves SSH

```powershell
ssh-keygen -t ed25519 -f $HOME\.ssh\mini-cloud-aws -C "mini-cloud-aws"
```

- `mini-cloud-aws` → clave **privada** (no sale nunca del equipo).
- `mini-cloud-aws.pub` → clave **pública**, la que se le dará a AWS con Terraform.

> **Decisión:** generar la clave en local en vez de dejar que AWS la cree y descargar un `.pem`. Así la clave privada **nace y se queda** en el equipo; nunca viaja por internet.

## Decisiones técnicas justificadas (Sprint 0)

| Decisión | Alternativa | Por qué |
|---|---|---|
| Asegurar la cuenta antes de crear nada | Empezar directamente con Terraform | Práctica profesional: la cuenta es el activo más crítico |
| Usuario IAM para el día a día | Usar el root | Limita el daño si se comprometen las credenciales |
| Budget con alertas | Revisar la factura a mano | Aviso automático antes de un gasto inesperado |
| Clave SSH `ed25519` generada en local | Key pair generado por AWS (`.pem`) | La clave privada nunca sale del equipo |
| Credenciales en `~/.aws/credentials` | Ponerlas en `providers.tf` | El código se puede subir a Git sin exponer secretos |

---

# Sprint 1 — Infraestructura con Terraform (bitácora técnica)

## Objetivo y alcance

Crear por código (**Infraestructura como Código**) toda la infraestructura donde correrá el clúster k3s: red, cortafuegos y máquinas. Después, configurar las máquinas con Ansible e instalar k3s, igual que en el proyecto original.

## Estado del Sprint 1

| Objetivo | Solución | Estado |
|---|---|---|
| Configurar el provider de AWS | `providers.tf` | ✅ |
| Red propia | `red.tf`: VPC, subnet pública, Internet Gateway, rutas | ✅ |
| Cortafuegos | Security Group (SSH solo desde mi IP + tráfico interno) | ⬜ |
| Máquinas | 3 instancias EC2 (1 control plane + 2 workers) | ⬜ |
| Configuración | Ansible | ⬜ |
| Runtime | k3s | ⬜ |

## Arquitectura (objetivo del Sprint 1)

```text
                         Internet
                            │
                   ┌────────┴────────┐
                   │ Internet Gateway │
                   └────────┬────────┘
┌──────────── VPC mini-cloud-vpc 10.0.0.0/16 (eu-north-1) ─────────────┐
│  ┌──────── Subnet pública 10.0.1.0/24 (eu-north-1a) ──────────────┐  │
│  │   cp  → control plane (k3s server)                              │  │
│  │   w1  → worker (Ingress)                                        │  │
│  │   w2  → worker (base de datos)                                  │  │
│  └─────────────────────────────────────────────────────────────────┘  │
│  Route table: 0.0.0.0/0 → Internet Gateway                            │
└───────────────────────────────────────────────────────────────────────┘
```

Equivalencias con el proyecto en Proxmox:

| Proxmox | AWS |
|---|---|
| Red de casa `192.168.1.x` | **VPC** `10.0.0.0/16` |
| Segmento de red / switch | **Subnet** `10.0.1.0/24` |
| Salida a internet del router | **Internet Gateway** |
| El router decidiendo por dónde sale el tráfico | **Route Table** |
| Firewall `ufw` | **Security Groups** (+ `ufw` si se quiere) |
| VMs 100/101/102 | Instancias **EC2** |

## Fase 1 — Provider (`terraform/providers.tf`)

```hcl
terraform {
  required_version = ">= 1.5"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = "eu-north-1"
}
```

- `version = "~> 5.0"` fija la familia de versiones del provider → proyecto **reproducible**.
- **No hay credenciales en el código**: Terraform las toma de la configuración de la AWS CLI.
- La región es `eu-north-1` (Estocolmo) por una restricción de la cuenta (ver problema #1).

## Fase 2 — Red (`terraform/red.tf`)

| Recurso | Nombre | Para qué |
|---|---|---|
| `aws_vpc` | `mini-cloud-vpc` | Red privada y aislada, `10.0.0.0/16` (~65 000 IPs), con DNS interno activado |
| `aws_internet_gateway` | `mini-cloud-igw` | Puerta de la VPC hacia internet |
| `aws_subnet` | `mini-cloud-subnet-publica` | `10.0.1.0/24` en `eu-north-1a`; `map_public_ip_on_launch = true` para que las instancias tengan IP pública |
| `aws_route_table` | `mini-cloud-rt-publica` | Ruta `0.0.0.0/0` → Internet Gateway |
| `aws_route_table_association` | — | Conecta la tabla de rutas con la subnet |

Concepto clave: **dependencias implícitas**. Al escribir `vpc_id = aws_vpc.mini_cloud.id`, Terraform deduce que debe crear primero la VPC y después el resto.

Resultado del `apply`:

```text
aws_internet_gateway.igw
aws_route_table.publica
aws_route_table_association.publica
aws_subnet.publica
aws_vpc.mini_cloud
```

> **Por qué subnet pública y sin NAT Gateway:** un NAT Gateway cuesta ~30 USD/mes. Con una subnet pública las máquinas salen a internet y se accede a ellas por SSH sin ese coste. La seguridad la darán los **Security Groups** (solo SSH desde mi IP).

## Cómo reproducir hasta aquí

```powershell
# Requisito: Sprint 0 hecho (AWS CLI configurada, región eu-north-1)
cd terraform
terraform init      # descarga el provider de AWS
terraform plan      # muestra lo que va a crear (no toca nada)
terraform apply     # lo crea de verdad (pide confirmar con "yes")

# Verificar
terraform state list
aws ec2 describe-vpcs --filters "Name=tag:Name,Values=mini-cloud-vpc" --query "Vpcs[].VpcId" --output text

# Borrar todo (para no gastar créditos cuando no se usa)
terraform destroy
```

## Bitácora de problemas encontrados y soluciones

**1. `UnauthorizedOperation` por una Service Control Policy al crear la VPC (el gran bloqueo).**

*Síntoma:* `terraform apply` falló con:

```text
UnauthorizedOperation: ... is not authorized to perform: ec2:CreateVpc
... with an explicit deny in a service control policy
```

El usuario tenía `AdministratorAccess`, así que en teoría podía hacerlo todo.

*Diagnóstico, paso a paso:*

| Prueba | Resultado | Conclusión |
|---|---|---|
| Leer el error con calma | *"explicit deny in a service control policy"* | No era un fallo del código ni de IAM, sino una **SCP** |
| `aws organizations describe-organization` | La cuenta pertenece a una **AWS Organization** con SCP activadas | La cuenta de prueba es una cuenta **miembro** con reglas impuestas desde arriba |
| Intentar ver o quitar la SCP | `AccessDenied`; no se puede entrar en Organizations | La regla no se puede modificar desde esta cuenta |
| `describe-vpcs` en `eu-west-1` y `us-east-1` | Bloqueado en ambas | — |
| Observar la consola web | Dejaba lanzar instancias, y la URL indicaba `eu-north-1` | **Pista clave:** la consola estaba en otra región |
| `aws ec2 describe-vpcs --region eu-north-1` | ✅ Funciona | Confirmado |

*Causa raíz:* la cuenta de prueba (con créditos) tiene una **SCP que restringe las regiones**: solo permite trabajar en **Estocolmo (`eu-north-1`)**. El proyecto estaba configurado en Irlanda (`eu-west-1`).

*Solución:* cambiar la región en los tres sitios donde aparecía:

1. CLI → `aws configure set region eu-north-1`
2. `providers.tf` → `region = "eu-north-1"`
3. `red.tf` → `availability_zone = "eu-north-1a"`

*Conceptos aprendidos:*

- **IAM vs SCP:** IAM concede permisos dentro de una cuenta; la SCP pone el **techo** de la organización. Los permisos efectivos son la **intersección** de ambos.
- **Un deny explícito siempre gana**, aunque el usuario tenga `AdministratorAccess`, e incluso para el usuario root de una cuenta miembro.
- La **cuenta de gestión** de una organización no está sujeta a las SCP.
- Restringir regiones es un uso muy habitual de las SCP (control de costes, cumplimiento legal sobre dónde se guardan los datos, cuentas sandbox).
- **Las zonas de disponibilidad dependen de la región** (`eu-north-1a`): al cambiar de región hay que revisarlas también.
- Técnica de diagnóstico: **comparar lo que funciona con lo que falla** (consola vs CLI) y buscar la diferencia.

**2. Confusión entre IAM y AWS Organizations en la consola.**
Buscando la SCP se entró en *IAM → Políticas* (más de 1600 políticas). Las SCP no están ahí: viven en el servicio **AWS Organizations**. → Lección: **IAM** gestiona permisos *dentro* de una cuenta; **Organizations** gestiona reglas *por encima* de las cuentas.

## Decisiones técnicas justificadas (Sprint 1)

| Decisión | Alternativa | Por qué |
|---|---|---|
| VPC propia | Usar la *default VPC* que trae AWS | Entender y controlar cada pieza; es lo que se hace en proyectos reales |
| Subnet pública con IP pública | Subnet privada + NAT Gateway | Evita ~30 USD/mes; la seguridad la dan los Security Groups |
| Una sola AZ (`eu-north-1a`) | Varias AZ | Laboratorio de bajo coste; la alta disponibilidad multi-AZ queda como mejora |
| Provider con versión fijada (`~> 5.0`) | Sin restricción de versión | Reproducibilidad |
| Región `eu-north-1` | `eu-west-1` (plan inicial) | Restricción por SCP de la cuenta de prueba |

## Seguridad y secretos

- **Ningún secreto en el repositorio.** El `.gitignore` excluye `.terraform/`, `*.tfstate*`, `*.tfvars`, `.csv` y claves.
- El **estado de Terraform** (`terraform.tfstate`) se mantiene en local y **no se versiona**: describe toda la infraestructura y puede contener datos sensibles.
- Las access keys viven solo en `~/.aws/credentials`; la clave SSH privada solo en `~/.ssh/`.
- Cuenta root protegida con MFA y no usada en el día a día.

## Mejoras pendientes / próximos pasos

- **Security Group:** SSH (`22`) solo desde mi IP, API de k3s (`6443`), HTTP/HTTPS para el Ingress y todo el tráfico interno entre nodos.
- **Instancias EC2:** 3 × `t3.small` (Ubuntu 24.04) con la clave SSH pública vía `aws_key_pair`.
- **Ansible + k3s:** reutilizar los playbooks del proyecto original adaptando inventario e IPs.
- Mover el estado de Terraform a un **backend remoto en S3** (con bloqueo) cuando el proyecto lo necesite.
- Usar **variables** (`variables.tf`) para región, CIDR y tipo de instancia en lugar de valores fijos.
- Apagar o destruir las instancias cuando no se usen para ahorrar créditos.
