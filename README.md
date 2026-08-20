# RockitCloud Terraform Modules
Коллекция Terraform-модулей для RockitCloud.
## Модули
| Модуль | Описание |
| --- | --- |
| [`eks`](modules/eks) | Kubernetes-кластер и managed node groups |
## Использование
```hcl
module "eks" {
  source = "git::https://github.com/C2Devel/terraform-rockitcloud-modules.git//modules/eks?ref=develop"
}
```

Version tags are not published yet. Pin `ref` to `develop` or to a specific commit until a tagged release exists.

