# RockitCloud Terraform Modules
Коллекция Terraform-модулей для RockitCloud.
## Модули
| Модуль | Описание |
| --- | --- |
| [`eks`](modules/eks) | Kubernetes-кластер и managed node groups |
## Использование
```hcl
module "eks" {
  source = "git::https://github.com/C2Devel/terraform-rockitcloud-modules.git//modules/eks?ref=v1.0.0"
}

