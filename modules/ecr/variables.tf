variable "name" {
  description = "Repository name. Use a namespace prefix to group by project (e.g. 'exemplar/api')."
  type        = string
}

variable "max_tagged_images" {
  description = "Number of tagged images to retain. Older images are expired automatically."
  type        = number
  default     = 10
}
