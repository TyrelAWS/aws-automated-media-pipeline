\# Cloud-Native Automated Media Processing Pipeline



A fully automated, event-driven serverless image analysis pipeline built on AWS using Terraform. This project demonstrates infrastructure-as-code (IaC), serverless orchestrations, computer vision integration, and cloud security best practices.



\## 🏗️ Architecture Overview


![AWS Automated Media Pipeline Architecture Diagram](architecture_diagram.png)

The architecture is built entirely on AWS and managed via Terraform:

1\. \*\*Intake:\*\* Images are uploaded to an \*\*Amazon S3\*\* bucket.

2\. \*\*Decoupling:\*\* S3 triggers an event notification sent to an \*\*Amazon SQS\*\* queue to guarantee message delivery and decouple the architecture.

3\. \*\*Compute:\*\* An \*\*AWS Lambda\*\* function pulls messages from the queue, extracts the image metadata, and sends it to the processing engine.

4\. \*\*AI Engine:\*\* \*\*Amazon Rekognition\*\* analyzes the image using computer vision to detect objects and labels.

5\. \*\*Storage:\*\* The detected labels, along with file metadata and timestamps, are stored in an \*\*Amazon DynamoDB\*\* table.

6\. \*\*Configuration:\*\* Core resource names and configuration strings are securely retained within \*\*AWS Systems Manager (SSM) Parameter Store\*\*.



\## 🛠️ Tech Stack \& Skills Demonstrated



\* \*\*Infrastructure as Code:\*\* Terraform (State management, resource provisioning, explicit dependency tracking)

\* \*\*Cloud Provider:\*\* Amazon Web Services (AWS)

\* \*\*Serverless Compute:\*\* AWS Lambda (Python 3.12)

\* \*\*Storage \& Databases:\*\* Amazon S3, Amazon DynamoDB

\* \*\*Messaging:\*\* Amazon SQS, Amazon SNS

\* \*\*AI/ML:\*\* Amazon Rekognition

\* \*\*Security:\*\* IAM Roles \& Least-Privilege Policies, SSM Parameter Store



\## 🚀 Key Engineering Challenges Solved



\### 1. Eliminating Race Conditions in Event Notifications

During deployment, AWS S3 requires target queues to have active permissions \*before\* a bucket notification configuration can be successfully verified. Implemented explicit Terraform dependency declarations (`depends\_on`) ensuring IAM policies and SQS queue configurations fully propagate prior to bucket modification, eradicating `PutBucketNotificationConfiguration` API errors.



\### 2. State Discrepancy Mitigation

Faced and resolved resource duplication issues with AWS SSM Parameters during deployment rollbacks by introducing targeted configuration overrides (`overwrite = true`), guaranteeing seamless, idempotent execution pathways.



\## 📈 Future Enhancements

\* Implement an automated frontend dashboard using React to showcase analyzed images in real-time.

\* Add an Amazon SNS layer to text or email alerts for specific high-confidence labels (e.g., flagging inappropriate content).

