output "repositories" {
  value = {
    for name, repository in aws_ecr_repository.images : name => repository.repository_url
  }
}

output "tag_mutability" {
  value = {
    for name, repository in aws_ecr_repository.images : name => {
      mode       = repository.image_tag_mutability
      exclusions = [for filter in repository.image_tag_mutability_exclusion_filter : filter.filter]
    }
  }
}
