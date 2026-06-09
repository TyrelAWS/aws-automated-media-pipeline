import boto3
import json

s3_client = boto3.client('s3')
rekognition_client = boto3.client('rekognition')
dynamodb = boto3.resource('dynamodb')
sns_client = boto3.client('sns')
ssm_client = boto3.client('ssm')

TABLE_NAME = ssm_client.get_parameter(Name='/image_pipeline/dynamodb_table')['Parameter']['Value']
SNS_TOPIC_ARN = ssm_client.get_parameter(Name='/image_pipeline/sns_arn')['Parameter']['Value']

table = dynamodb.Table(TABLE_NAME)

def lambda_handler(event, context):
    try:
        for record in event['Records']:
            s3_event = json.loads(record['body'])
            
            # 🔥 THE FIX: Check if this is AWS's initial connection test message
            if 'Event' in s3_event and s3_event['Event'] == 's3:TestEvent':
                print("Received Amazon S3 connection TestEvent. Skipping processing.")
                continue # Tells the loop to skip to the next item safely
            
            # Normal processing flow continues here if it's a real file upload
            bucket = s3_event['Records'][0]['s3']['bucket']['name']
            image_name = s3_event['Records'][0]['s3']['object']['key']
            
            # Generate Presigned URL
            presigned_url = s3_client.generate_presigned_url(
                'get_object',
                Params={'Bucket': bucket, 'Key': image_name},
                ExpiresIn=3600 
            )

            # Call Rekognition
            response = rekognition_client.detect_labels(
                Image={'S3Object': {'Bucket': bucket, 'Name': image_name}},
                MaxLabels=10,
                MinConfidence=75
            )
            labels = [label['Name'] for label in response['Labels']]
            
            # Save to DynamoDB
            table.put_item(
                Item={
                    'ImageName': image_name,
                    'Bucket': bucket,
                    'Labels': labels,
                    'ViewLink': presigned_url
                }
            )
            print(f"Successfully processed queue item: {image_name}")
            
        return {'statusCode': 200}

    except Exception as e:
        error_message = f"ALERT: SQS Image processing pipeline failed. Details: {str(e)}"
        print(error_message)
        
        sns_client.publish(
            TopicArn=SNS_TOPIC_ARN,
            Message=error_message,
            Subject="⚠️ AWS Pipeline Failure Alert (SQS)"
        )
        #  THE FIX: Tell SQS the function finished processing the error message successfully
        return {'statusCode': 200}