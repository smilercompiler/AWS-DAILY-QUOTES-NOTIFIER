# -----------------------------
# CONFIGURATION
# -----------------------------
$Region = "ap-south-1"
$LambdaName = "DailyQuoteNotifier"

# Use your actual IAM role ARN here
$RoleArn = "arn:aws:iam::440744238170:role/DailyQuoteLambdaRole"

$DDBTable = "Subscribers"
$SNSTopic = "QuoteNotifierTopic"
$ZipFile = "daily_quote_notifier.zip"

# Emails to subscribe
$Email1 = "ananyakota05@gmail.com"
$Email2 = "ananyaaa335@gmail.com"

# Generate unique S3 bucket name
$timestamp = Get-Date -Format "yyyyMMddHHmmss"
$S3Bucket = "daily-quotes-bucket-$timestamp"

# -----------------------------
# 1. Create DynamoDB Table
# -----------------------------
$existingTables = aws dynamodb list-tables --region $Region | ConvertFrom-Json
if ($existingTables.TableNames -contains $DDBTable) {
    Write-Host "DynamoDB table $DDBTable already exists. Skipping creation..."
} else {
    Write-Host "Creating DynamoDB table..."
    aws dynamodb create-table `
        --table-name $DDBTable `
        --attribute-definitions AttributeName=email,AttributeType=S `
        --key-schema AttributeName=email,KeyType=HASH `
        --billing-mode PAY_PER_REQUEST `
        --region $Region
}

# -----------------------------
# 2. Create S3 Bucket
# -----------------------------
Write-Host "Creating unique S3 bucket: $S3Bucket"
aws s3 mb "s3://$S3Bucket" --region $Region

# -----------------------------
# 3. Create SNS Topic
# -----------------------------
Write-Host "Creating SNS topic..."
$TopicArn = aws sns create-topic --name $SNSTopic --region $Region | ConvertFrom-Json
Write-Host "SNS Topic ARN: $($TopicArn.TopicArn)"

# Subscribe emails
Write-Host "Subscribing emails..."
aws sns subscribe --topic-arn $TopicArn.TopicArn --protocol email --notification-endpoint $Email1
aws sns subscribe --topic-arn $TopicArn.TopicArn --protocol email --notification-endpoint $Email2

# -----------------------------
# 4. Package Lambda
# -----------------------------
if (!(Test-Path -Path "daily_quote_notifier.py")) {
    Write-Host "ERROR: daily_quote_notifier.py not found!" -ForegroundColor Red
    exit
}

Write-Host "Packaging Lambda..."
Compress-Archive -Path daily_quote_notifier.py -DestinationPath $ZipFile -Force

# -----------------------------
# 5. Create or Update Lambda function
# -----------------------------
$existingLambda = aws lambda list-functions --region $Region | ConvertFrom-Json
if ($existingLambda.Functions.FunctionName -contains $LambdaName) {
    Write-Host "Lambda function exists. Updating code..."
    aws lambda update-function-code `
        --function-name $LambdaName `
        --zip-file fileb://$ZipFile `
        --region $Region
} else {
    Write-Host "Creating Lambda function..."
    aws lambda create-function `
        --function-name $LambdaName `
        --runtime python3.11 `
        --role $RoleArn `
        --handler daily_quote_notifier.lambda_handler `
        --zip-file fileb://$ZipFile `
        --region $Region
}

Start-Sleep -Seconds 5

# -----------------------------
# 6. Upload default quotes to S3
# -----------------------------
Write-Host "Uploading default quotes..."
$DefaultQuotes = @'
{
    "happy": ["Happiness is a choice!", "Smile, it's contagious!"],
    "motivational": ["Push yourself, because no one else will.", "Dream big and dare to fail."],
    "calm": ["Breathe in, breathe out, relax.", "Peace comes from within."]
}
'@

$DefaultQuotes | Out-File quotes.json -Encoding utf8
aws s3 cp quotes.json "s3://$S3Bucket/quotes.json" --region $Region
Remove-Item quotes.json

# -----------------------------
# 7. Test Lambda function
# -----------------------------
Write-Host "Testing daily quote trigger..."
aws lambda invoke `
    --function-name $LambdaName `
    --payload '{}' `
    output.json `
    --region $Region

if (Test-Path "output.json") {
    Get-Content output.json
} else {
    Write-Host "Lambda test failed, output.json not created."
}

# -----------------------------
# 8. Create CloudWatch Event rule (Daily Trigger)
# -----------------------------
# -----------------------------
# CloudWatch Event rule (Daily Trigger)
# -----------------------------
Write-Host "Creating CloudWatch Event rule..."
$Rule = aws events put-rule `
    --name DailyQuoteTrigger `
    --schedule-expression "rate(1 day)" `
    --region $Region | ConvertFrom-Json

$RuleArn = $Rule.RuleArn
$LambdaArn = "arn:aws:lambda:ap-south-1:440744238170:function:DailyQuoteNotifier"


# Use unique statement ID to avoid conflict
$StatementId = "daily-event-$((Get-Date).ToString('yyyyMMddHHmmss'))"

Write-Host "Adding Lambda permission for CloudWatch..."
aws lambda add-permission `
    --function-name $LambdaName `
    --statement-id $StatementId `
    --action 'lambda:InvokeFunction' `
    --principal events.amazonaws.com `
    --source-arn $RuleArn `
    --region $Region

Write-Host "Attaching Lambda to CloudWatch rule..."
$TargetJson = @"
[
  {
    ""Id"": ""1"",
    ""Arn"": ""$LambdaArn""
  }
]
"@

aws events put-targets --rule DailyQuoteTrigger --targets $TargetJson --region $Region


Write-Host "Setup complete! Emails will receive daily quotes."
