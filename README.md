# Decentralized Scientific Publishing Platform

A blockchain-based platform that revolutionizes academic publishing by removing traditional gatekeepers and democratizing scientific knowledge while maintaining quality standards.

## Overview

This platform enables scientists to publish research directly without journal intermediaries, utilizing a transparent peer review system incentivized through token rewards. The platform ensures researchers retain copyright while making papers permanently accessible, and generates micropayments to authors when their work is cited.

## Key Features

- **Open Access Publishing**: Scientists can publish directly without journal gatekeepers
- **Transparent Peer Review**: Review process is open and incentivized with token rewards
- **Author Copyright Retention**: Researchers maintain full rights to their work
- **Permanent Accessibility**: Papers are permanently stored on the blockchain
- **Citation Micropayments**: Authors receive payments when their work is cited
- **Reputation Building**: Quality contributions build verifiable academic reputation

## Smart Contracts

This project consists of two main smart contracts:

1. **Peer Review Coordination Contract**: 
   - Matches submitted papers with qualified reviewers
   - Implements configurable peer review processes
   - Rewards reviewers with tokens for quality evaluations
   - Aggregates feedback into publication decisions

2. **Citation Tracking & Micropayments Contract**:
   - Monitors citations between published papers
   - Automatically distributes micropayments to authors
   - Calculates research impact scores
   - Provides transparent attribution tracking

## Development

This project is built with Clarity smart contracts on the Stacks blockchain. For local development:

1. Install dependencies: `npm install`
2. Run tests: `npm test`
3. Check contracts: `clarinet check`

## License

This project is licensed under the MIT License.