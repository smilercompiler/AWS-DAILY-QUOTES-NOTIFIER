import json
import boto3
import random
import uuid

# -----------------------------
# AWS Clients
# -----------------------------
dynamodb = boto3.resource('dynamodb')
s3 = boto3.client('s3')
sns = boto3.client('sns')

# -----------------------------
# Configuration
# -----------------------------
DDB_TABLE = "Subscribers"
S3_BUCKET = "daily-quotes-bucket"
S3_KEY = "quotes.json"
SNS_TOPIC_ARN = "arn:aws:sns:ap-south-1:440744238170:QuoteNotifierTopic"

# Predefined subscribers
SUBSCRIBERS = [
    {"email": "ananyakota05@gmail.com", "mood": "happy"},
    {"email": "ananyaaa335@gmail.com", "mood": "motivational"}
]

# -----------------------------
# Quotes Example (default if S3 empty)
# -----------------------------
DEFAULT_QUOTES = {
    "happy": ["Happiness is a choice! 😊", "Smile, it's contagious! 😄"],
    "motivational": ["Push yourself, because no one else will. 💪", "Dream big and dare to fail. 🚀"],
    "calm": ["Breathe in, breathe out, relax. 🌿", "Peace comes from within. 🕊️"]
}

# -----------------------------
# Lambda Handler
# -----------------------------
def lambda_handler(event, context):
    """
    Handles:
    1. API requests: subscribe users / upload quotes
    2. Daily trigger: send quotes automatically
    """

    # Check if triggered by API Gateway
    if "httpMethod" in event:
        path = event.get("path", "")
        body = json.loads(event.get("body", "{}"))

        # -----------------------------
        # API: Subscribe new user
        # -----------------------------
        if path == "/subscribe":
            email = body.get("email")
            mood = body.get("mood", "happy")
            if not email:
                return {"statusCode": 400, "body": json.dumps("Email required")}
            
            # Store in DynamoDB
            table = dynamodb.Table(DDB_TABLE)
            table.put_item(Item={'email': email, 'mood': mood})
            return {"statusCode": 200, "body": json.dumps(f"{email} subscribed with mood '{mood}'")}

        # -----------------------------
        # API: Upload quotes JSON
        # -----------------------------
        elif path == "/upload-quotes":
            quotes = body.get("quotes")
            if not quotes:
                return {"statusCode": 400, "body": json.dumps("Quotes JSON required")}
            
            s3.put_object(Bucket=S3_BUCKET, Key=S3_KEY, Body=json.dumps(quotes))
            return {"statusCode": 200, "body": json.dumps("Quotes uploaded successfully")}

        else:
            return {"statusCode": 404, "body": json.dumps("Invalid path")}

    # -----------------------------
    # Daily Trigger: send quotes
    # -----------------------------
    else:
        # Load quotes from S3
        try:
            obj = s3.get_object(Bucket=S3_BUCKET, Key=S3_KEY)
            quotes = json.loads(obj['Body'].read().decode('utf-8'))
        except Exception:
            quotes = DEFAULT_QUOTES

        # Load subscribers from DynamoDB if exists, else use predefined
        try:
            table = dynamodb.Table(DDB_TABLE)
            response = table.scan()
            subscribers = response.get("Items", SUBSCRIBERS)
        except Exception:
            subscribers = SUBSCRIBERS

        # Send quotes
        for user in subscribers:
            email = user.get("email")
            mood = user.get("mood", "happy")
            mood_quotes = quotes.get(mood, quotes.get("happy"))
            selected_quote = random.choice(mood_quotes)

            # Publish via SNS
        sns.publish(
    TopicArn=SNS_TOPIC_ARN,
    Message=selected_quote,
    Subject=f"Your {mood} quote of the day!"
)


        return {"status": "success", "notified_users": len(subscribers)}
