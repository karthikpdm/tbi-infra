variable "layer_name" {
  description = "Name of the Lambda Layer"
  type        = string
}

variable "layer_zip_path" {
  description = "Path to ZIP file for the layer"
  type        = string
}

variable "runtimes" {
  description = "List of runtimes supported"
  type        = list(string)
}