# Communication App Test Matrix

This directory contains the complete test suite for the Communication app (Twilio integration).

## Overview

The Communication app provides:
- Twilio Conversations (chat messaging)
- Twilio Voice (calls with recording)
- Phone number provisioning
- A2P (Application-to-Person) compliance

## Golden Flow Tests (CF-*)

### CF-1: Authentication + Token Minting
**Endpoint:** `POST /v1/twilio/token`

| Step | Action | Expected Result |
|------|--------|-----------------|
| 1 | Request with valid API key | 200 OK |
| 2 | Include capability: "chat" | Token includes chat grant |
| 3 | Include capability: "voice" | Token includes voice grant |
| 4 | Verify token JWT structure | Valid Twilio Access Token |

**Events Generated:**
- `communication.session_started`
- `communication.twilio_token_minted`

### CF-2: Chat Message Flow
**Endpoint:** `POST /v1/twilio/conversations/{sid}/messages`

| Step | Action | Expected Result |
|------|--------|-----------------|
| 1 | Create conversation | Conversation SID returned |
| 2 | Add participant | Participant added to conversation |
| 3 | Send message | Message SID returned |
| 4 | Receive webhook callback | Message status updated |

**Events Generated:**
- `communication.conversation_created`
- `communication.message_sent`
- `communication.message_received`

### CF-3: Call Lifecycle
**Endpoint:** `POST /v1/twilio/calls`

| Step | Action | Expected Result |
|------|--------|-----------------|
| 1 | Initiate outbound call | Call SID returned |
| 2 | Call connected | Status: in-progress |
| 3 | Call ended | Status: completed |
| 4 | Recording uploaded | Blob reference returned |

**Events Generated:**
- `communication.call_started`
- `communication.call_ended`
- `communication.call_recording_uploaded`

---

## Feature Tests

### Phone Number Purchase
**Endpoint:** `POST /v1/twilio/phone-numbers`

| Test Case | Input | Expected |
|-----------|-------|----------|
| Search available numbers | area_code: "415" | List of available numbers |
| Purchase number | phone_number: "+14155551234" | Number SID returned |
| Configure number | voice_url, sms_url | Webhooks configured |

**Events Generated:**
- `communication.number_purchased`

### A2P Compliance
**Endpoint:** `POST /v1/twilio/a2p/brand`

| Test Case | Input | Expected |
|-----------|-------|----------|
| Create brand | company_name, ein | Brand SID returned |
| Create campaign | use_case, sample_messages | Campaign SID returned |
| Check status | brand_sid | Status: approved/pending/rejected |

**Events Generated:**
- `communication.a2p_status_updated`

### Messaging UI Integration
| Test Case | Description |
|-----------|-------------|
| Load conversations | Fetch all user conversations |
| Real-time updates | Webhook updates conversation list |
| Message history | Pagination through message history |
| Media attachments | Send/receive MMS with media |

### Call Recording
| Test Case | Description |
|-----------|-------------|
| Enable recording | Set record=true on call |
| Access recording | Retrieve recording URL |
| Upload to blob | Recording stored in blob storage |
| Delete recording | Remove recording after upload |

---

## Expected Events List

All events follow the schema: `communication.<event_type>`

| Event | Description | Key Metadata |
|-------|-------------|--------------|
| `communication.session_started` | User initiated communication session | userId, sessionId |
| `communication.twilio_token_minted` | Access token generated | capabilities[], expiresIn |
| `communication.conversation_created` | New conversation started | conversationSid, participants[] |
| `communication.message_sent` | Message sent from user | messageSid, conversationSid, body |
| `communication.message_received` | Message received by user | messageSid, from, body |
| `communication.call_started` | Voice call initiated | callSid, from, to, direction |
| `communication.call_ended` | Voice call completed | callSid, duration, status |
| `communication.call_recording_uploaded` | Recording saved to blob | callSid, blobRef, duration |
| `communication.number_purchased` | Phone number acquired | phoneSid, phoneNumber, capabilities |
| `communication.a2p_status_updated` | A2P compliance status changed | brandSid, status, rejectionReason |

---

## Dashboard Verification Steps

### 1. Filter Communication Events
```bash
# In Orion Dashboard, filter events by type
Event Type: communication.*
Time Range: Last 24 hours
```

### 2. Verify message_sent Metadata
Expected fields:
- `messageSid`: Twilio message SID (SM...)
- `conversationSid`: Conversation SID (CH...)
- `body`: Message content (may be truncated)
- `mediaUrls`: Array of media attachments (if MMS)
- `timestamp`: ISO 8601 timestamp

### 3. Verify call_recording_uploaded Metadata
Expected fields:
- `callSid`: Twilio call SID (CA...)
- `blobRef`: Orion blob reference
- `duration`: Recording duration in seconds
- `format`: Audio format (wav/mp3)
- `sizeBytes`: File size

### 4. Example Brain Queries
```
# Query recent conversations
"Show me all conversations from the last week"

# Query call duration
"What was the average call duration yesterday?"

# Query messaging volume
"How many messages were sent to +1234567890?"

# Query A2P status
"What is the current A2P compliance status?"
```

---

## Running Tests

```bash
# Run full golden flow
./golden_flow.sh

# Run individual tests
./test_twilio_token.sh
./test_events.sh
./verify_dashboard.sh
```

## Environment Variables Required

```bash
export ORION_API_KEY="your-api-key"
export ORION_BASE_URL="https://api.orion.example.com"
export TWILIO_ACCOUNT_SID="ACxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx"
export TWILIO_AUTH_TOKEN="your-twilio-auth-token"
```

## Test Data

Test phone numbers (Twilio Magic Numbers):
- `+15005550006` - Valid number for testing
- `+15005550001` - Invalid number (returns error)
- `+15005550009` - Valid but unavailable

---

## Related Documentation

- [Twilio Conversations API](https://www.twilio.com/docs/conversations/api)
- [Twilio Voice API](https://www.twilio.com/docs/voice/api)
- [A2P 10DLC](https://www.twilio.com/docs/messaging/compliance/a2p-10dlc)
