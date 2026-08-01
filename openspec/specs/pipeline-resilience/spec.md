# Pipeline Resilience Specification

## Purpose

Diese Capability definiert Datenhaltbarkeit und Teilfehlerverhalten der
Aufnahme-Pipeline.

## Requirements

### Requirement: Raw transcript is durable first

The pipeline MUST persist the raw transcript before cleanup, classification or
summarization begins.

#### Scenario: A downstream stage fails

- **WHEN** cleanup, classification or summarization fails after transcription
- **THEN** the raw transcript remains recoverable
- **AND** the failure is reported for the affected stage without deleting the entry

### Requirement: Completion is persistent and explicit

The pipeline SHALL persist a processed entry as `ready` until the user confirms
it, and SHALL expose journal entries only after they reach `done`.

#### Scenario: The app closes before confirmation

- **WHEN** processing completed but the user has not confirmed the result
- **THEN** restarting the app recovers the entry as ready for review
- **AND** the entry is not silently shown as an accepted journal entry
