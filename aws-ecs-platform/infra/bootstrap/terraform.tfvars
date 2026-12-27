project     = "ecs-platform"
environment = "test"

hosted_zone_id     = "Z0123456789EXAMPLE"
application_domain = "app.example.com"
signoz_domain      = "observer.app.example.com"

application_vpc_cidr   = "10.20.0.0/16"
observability_vpc_cidr = "10.30.0.0/16"

signoz_ui_allowed_cidrs  = ["203.0.113.0/24"]
signoz_ssh_allowed_cidrs = []

signoz_ami_id = "ami-0123456789abcdef0"
