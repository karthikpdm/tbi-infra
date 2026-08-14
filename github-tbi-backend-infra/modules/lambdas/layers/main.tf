resource "aws_lambda_layer_version" "lambda_layer" {
  layer_name          = var.layer_name

  filename            = var.layer_zip_path
  source_code_hash    = filebase64sha256(var.layer_zip_path)

  compatible_runtimes = var.runtimes
}