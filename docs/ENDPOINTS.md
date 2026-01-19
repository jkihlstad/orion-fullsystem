# API Endpoints Reference

## Gateway Endpoints

### Events
- `POST /v1/events/ingest` - Ingest event envelopes
- `GET /v1/events/query` - Query events

### Blobs
- `POST /v1/blobs/uploadUrl` - Get presigned upload URL
- `GET /v1/blobs/:id` - Retrieve blob

### Brain/Query
- `POST /v1/brain/query` - Neural query endpoint
- `GET /v1/brain/status` - Brain service status

## Convex Ingestion Store

### Mutations
- `insertBatch` - Insert batch of events
- `deleteByIds` - Delete events by ID

### Queries
- `getByTimeRange` - Query events by time range
- `getByEventType` - Query events by type

## Social Backend

### User
- `POST /user/create` - Create user
- `GET /user/:id` - Get user profile
- `PUT /user/:id` - Update user

### Connections
- `POST /connections/request` - Send connection request
- `POST /connections/accept` - Accept connection
- `GET /connections/list` - List connections

## Event Types (suite-contracts)

### Finance
- `finance.transaction_created`
- `finance.receipt_uploaded`
- `finance.budget_updated`

### Social
- `social.post_created`
- `social.connection_requested`
- `social.message_sent`

### Health
- `health.workout_logged`
- `health.sleep_recorded`
- `health.nutrition_logged`

### Productivity
- `productivity.task_created`
- `productivity.task_completed`
- `productivity.calendar_event_created`

## Consent Scopes

- `analytics` - Basic analytics
- `personalization` - Personalized recommendations
- `cross_app` - Cross-app data sharing
- `third_party` - Third-party integrations
