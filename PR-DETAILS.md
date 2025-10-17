# Decentralized Scientific Publishing Platform

This PR implements two core smart contracts for a decentralized scientific publishing platform built with Clarity on the Stacks blockchain.

## Contracts Overview

### 1. Peer Review Coordination Contract

This contract manages the peer review process, allowing for:
- Paper submission by researchers
- Reviewer assignment
- Review submission with ratings and comments
- Review quality incentives through token rewards
- Multiple review types (open, single-blind, double-blind)

### 2. Citation Tracking & Micropayments Contract

This contract implements:
- Citation tracking between published papers
- Micropayment distribution to authors when cited
- Impact score calculations for papers
- Author statistics including h-index and citation metrics
- Citation reward pool management

## Key Features

- **Token-based Incentives**: Both contracts include fungible token implementations that reward valuable contributions
- **Researcher Profiles**: Tracks reputation and publication metrics
- **Transparent Review Process**: All review assignments and decisions are publicly verifiable
- **Automated Micropayments**: Authors receive rewards when their work is cited

## Technical Highlights

- Error handling with specific error codes
- Data structures optimized for efficient lookups
- Helper functions to maintain clean, modular code
- Read-only functions for easy data access
- Safeguards against duplicate citations and self-citations
- Mathematical utilities for impact factor and h-index calculations

Both contracts pass `clarinet check` and are ready for review.