# Privacy and AI Processing Specification

## Purpose

Diese Capability definiert die unverhandelbare Datenschutz- und
Nicht-Erfindungsgrenze der lokalen Verarbeitung.

## Requirements

### Requirement: On-device content processing

The application MUST process audio, transcription, cleanup, summarization and
classification on the user's device and MUST NOT send plaintext user content to
a cloud AI service.

#### Scenario: A recording is processed

- **WHEN** a user finishes a recording
- **THEN** every AI processing stage runs locally
- **AND** no audio or plaintext transcript is transmitted off-device

### Requirement: Encrypted persistence and transport

The application MUST persist user content only through the encrypted repository
boundary and MUST transmit only end-to-end encrypted content during sync.

#### Scenario: Content is stored or synchronized

- **WHEN** a recording, statement, task or category is persisted or synchronized
- **THEN** plaintext does not reach unencrypted durable storage or the network

### Requirement: AI output remains grounded

The application SHALL use AI only to clean, segment, summarize and classify
existing user statements. It MUST reject or replace output that invents facts,
translates unexpectedly, echoes prompts or violates the expected structure.

#### Scenario: Model output violates a guard

- **WHEN** a model output fails a language, grounding, count or structure guard
- **THEN** the pipeline uses the defined deterministic or verbatim fallback
- **AND** does not persist the invalid model output as accepted content
