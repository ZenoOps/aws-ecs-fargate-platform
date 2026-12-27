resource "aws_db_subnet_group" "database_subnets" {
  name       = var.name
  subnet_ids = var.subnet_ids
}

resource "aws_db_parameter_group" "postgresql_settings" {
  name_prefix = "${var.name}-"
  family      = "postgres17"
  parameter {
    name         = "rds.force_ssl"
    value        = "1"
    apply_method = "pending-reboot"
  }
}

resource "aws_db_instance" "postgresql" {
  identifier                      = var.name
  engine                          = "postgres"
  engine_version                  = "17"
  instance_class                  = var.rds_instance_class
  allocated_storage               = var.rds_storage_gib
  max_allocated_storage           = var.rds_max_storage_gib
  storage_type                    = "gp3"
  storage_encrypted               = true
  db_name                         = "app"
  username                        = "platform_admin"
  manage_master_user_password     = true
  db_subnet_group_name            = aws_db_subnet_group.database_subnets.name
  parameter_group_name            = aws_db_parameter_group.postgresql_settings.name
  vpc_security_group_ids          = [var.security_group_id]
  publicly_accessible             = false
  multi_az                        = true
  backup_retention_period         = 14
  backup_window                   = "02:00-03:00"
  maintenance_window              = "sun:03:30-sun:04:30"
  auto_minor_version_upgrade      = true
  apply_immediately               = false
  deletion_protection             = var.data_deletion_protection
  skip_final_snapshot             = false
  final_snapshot_identifier       = "${var.name}-final"
  copy_tags_to_snapshot           = true
  enabled_cloudwatch_logs_exports = ["postgresql", "upgrade"]
}
