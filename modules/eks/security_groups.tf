resource "aws_security_group" "cluster" {
  count = var.create && local.create_security_group ? 1 : 0

  name        = local.security_group_use_name_prefix ? null : local.security_group_name
  name_prefix = local.security_group_use_name_prefix ? "${local.security_group_name}-" : null
  description = local.security_group_description
  vpc_id      = var.vpc_id

  revoke_rules_on_delete = true

  tags = merge(
    local.security_group_common_tags,
    {
      Name = local.security_group_name
    },
    local.security_group_tags
  )

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_security_group" "node" {
  count = var.create && var.create_node_security_group ? 1 : 0

  name        = var.node_security_group_use_name_prefix ? null : local.node_security_group_name
  name_prefix = var.node_security_group_use_name_prefix ? "${local.node_security_group_name}-" : null
  description = var.node_security_group_description
  vpc_id      = var.vpc_id

  revoke_rules_on_delete = true

  tags = merge(
    local.security_group_common_tags,
    {
      Name = local.node_security_group_name
    },
    var.node_security_group_tags
  )

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_security_group_rule" "cluster_egress" {
  count = var.create && local.create_security_group ? 1 : 0

  type              = "egress"
  from_port         = 0
  to_port           = 0
  protocol          = "-1"
  cidr_blocks       = ["0.0.0.0/0"]
  security_group_id = aws_security_group.cluster[0].id
}

resource "aws_security_group_rule" "node_egress" {
  count = var.create && var.create_node_security_group && var.node_security_group_enable_recommended_rules ? 1 : 0

  type              = "egress"
  from_port         = 0
  to_port           = 0
  protocol          = "-1"
  cidr_blocks       = ["0.0.0.0/0"]
  security_group_id = aws_security_group.node[0].id
}

resource "aws_security_group_rule" "cluster_api" {
  for_each = var.create ? toset(local.cluster_api_access_cidrs) : toset([])

  type              = "ingress"
  from_port         = var.cluster_api_port
  to_port           = var.cluster_api_port
  protocol          = "tcp"
  cidr_blocks       = [each.value]
  description       = "Kubernetes API access from ${each.value}"
  security_group_id = local.cluster_security_group_id
}

resource "aws_security_group_rule" "cluster_from_node" {
  count = var.create && (local.create_security_group || local.provided_cluster_security_group_id != "") && (var.create_node_security_group || var.node_security_group_id != "") ? 1 : 0

  type                     = "ingress"
  from_port                = 0
  to_port                  = 0
  protocol                 = "-1"
  source_security_group_id = local.node_security_group_id
  description              = "Node to control-plane communication"
  security_group_id        = local.cluster_security_group_id
}

resource "aws_security_group_rule" "node_from_cluster" {
  count = var.create && (local.create_security_group || local.provided_cluster_security_group_id != "") && (var.create_node_security_group || var.node_security_group_id != "") ? 1 : 0

  type                     = "ingress"
  from_port                = 0
  to_port                  = 0
  protocol                 = "-1"
  source_security_group_id = local.cluster_security_group_id
  description              = "Control-plane to node communication"
  security_group_id        = local.node_security_group_id
}

resource "aws_security_group_rule" "node_self" {
  count = var.create && var.node_security_group_enable_recommended_rules && (var.create_node_security_group || var.node_security_group_id != "") ? 1 : 0

  type              = "ingress"
  from_port         = 0
  to_port           = 0
  protocol          = "-1"
  self              = true
  description       = "Node to node communication"
  security_group_id = local.node_security_group_id
}

resource "aws_security_group_rule" "cluster_additional" {
  for_each = var.create && (local.create_security_group || local.provided_cluster_security_group_id != "") ? local.security_group_additional_rule_instances : {}

  type                     = each.value.type
  from_port                = each.value.from_port
  to_port                  = each.value.to_port
  protocol                 = each.value.protocol
  cidr_blocks              = each.value.self || each.value.source_node_security_group || each.value.source_security_group_id != null ? null : each.value.cidr_blocks
  ipv6_cidr_blocks         = each.value.self || each.value.source_node_security_group || each.value.source_security_group_id != null ? null : each.value.ipv6_cidr_blocks
  self                     = each.value.self ? true : null
  source_security_group_id = each.value.source_node_security_group ? local.node_security_group_id : each.value.source_security_group_id
  description              = each.value.description
  security_group_id        = local.cluster_security_group_id
}

resource "aws_security_group_rule" "node_additional" {
  for_each = var.create && (var.create_node_security_group || var.node_security_group_id != "") ? local.node_security_group_additional_rule_instances : {}

  type                     = each.value.type
  from_port                = each.value.from_port
  to_port                  = each.value.to_port
  protocol                 = each.value.protocol
  cidr_blocks              = each.value.self || each.value.source_cluster_security_group || each.value.source_security_group_id != null ? null : each.value.cidr_blocks
  ipv6_cidr_blocks         = each.value.self || each.value.source_cluster_security_group || each.value.source_security_group_id != null ? null : each.value.ipv6_cidr_blocks
  self                     = each.value.self ? true : null
  source_security_group_id = each.value.source_cluster_security_group ? local.cluster_security_group_id : each.value.source_security_group_id
  description              = each.value.description
  security_group_id        = local.node_security_group_id
}
