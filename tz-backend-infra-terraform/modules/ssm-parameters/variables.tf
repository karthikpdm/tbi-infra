variable "name" {
  type = string
}

variable "description" {
  type = string
}

variable "type" {
  type = string   # String or StringList
}

variable "value" {
  type = list(string)   # ALWAYS list internally
}

variable "tags" {
  type = map(string)
}