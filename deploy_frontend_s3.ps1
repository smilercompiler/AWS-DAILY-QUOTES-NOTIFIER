# deploy_frontend_s3.ps1

# Variables
$region = "ap-south-1"
$timestamp = Get-Date -UFormat "%Y%m%d%H%M%S"
$bucketName = "daily-quotes-frontend-$timestamp"
$frontendFolder = ".\frontend"  # Folder containing index.html, style.css, script.js

Write-Output "Creating S3 bucket: $bucketName..."
aws s3api create-bucket `
    --bucket $bucketName `
    --region $region `
    --create-bucket-configuration LocationConstraint=$region

Write-Output "Disabling Block Public Access..."
aws s3api put-public-access-block `
    --bucket $bucketName `
    --public-access-block-configuration BlockPublicAcls=false,IgnorePublicAcls=false,BlockPublicPolicy=false,RestrictPublicBuckets=false

Write-Output "Setting bucket policy for public read..."
$policy = @{
    Version = "2012-10-17"
    Statement = @(
        @{
            Sid = "PublicReadGetObject"
            Effect = "Allow"
            Principal = "*"
            Action = "s3:GetObject"
            Resource = "arn:aws:s3:::$bucketName/*"
        }
    )
} | ConvertTo-Json -Depth 5

$policy | Out-File "bucket-policy.json" -Encoding ascii
aws s3api put-bucket-policy --bucket $bucketName --policy file://bucket-policy.json
Remove-Item "bucket-policy.json"

Write-Output "Enabling static website hosting..."
aws s3 website s3://$bucketName/ --index-document index.html

Write-Output "Uploading frontend files..."
aws s3 cp "$frontendFolder\index.html" s3://$bucketName/index.html
aws s3 cp "$frontendFolder\style.css" s3://$bucketName/style.css
aws s3 cp "$frontendFolder\script.js" s3://$bucketName/script.js

$websiteUrl = "http://$bucketName.s3-website-$region.amazonaws.com"
Write-Output "Frontend deployed successfully!"
Write-Output "Website URL: $websiteUrl"
