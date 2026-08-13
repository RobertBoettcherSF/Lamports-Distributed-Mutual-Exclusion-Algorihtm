# Lamport's Distributed Mutual Exclusion Algorithm

## Project Overview
This repository provides a highly robust, strongly-typed Ada 2012 implementation of Lamport's Distributed Mutual Exclusion algorithm. It is used to ensure safe access to a Critical Section (CS) among multiple nodes in a distributed system, relying on logical clocks to establish a global ordering of events.

## Features
- **Strong Typing**: Prevents arithmetic confusion by strictly delineating `Node_Id`, `Timestamp`, and `Message_Type`.
- **Standard Lamport Variant**: Implements the classic algorithm using priority queues, scalar clocks, and explicit `REQUEST`, `REPLY`, and `RELEASE` message broadcast paradigms.
- **Ricart-Agrawala Optimization Variant**: Replaces `RELEASE` messages with deferred replies, drastically cutting down network traffic by merging the exit and permission-grant phases.
- **Graceful Error Handling**: Automatically suppresses phantom `RELEASE` crashes and safely ignores duplicate/malformed network data.
- **Modular Interface**: Keeps data structures strictly private and only exposes required subprograms via `.ads`.

## Testing
This project embraces stringent Verification & Validation (V&V) principles essential for life-critical distributed systems. Testing begins with a pessimistic baseline assumption (i.e., that the software is broken and unreliable). The test suite comprises **13 rigorous behavioral tests** engineered to falsify this assumption.

### What the test categories verify:
1. **Functional Correctness**: Ensures logical clocks advance according to Lamport rules, Requests broadcast properly, and CS entry strictly respects the algorithmic invariants.
2. **Variant Integrity**: Proves that the `Lamport_Original` accurately processes priority queues and releases, while the `Ricart-Agrawala` successfully defers logic based purely on clock offsets.
3. **Edge Cases**: Validates complex concurrency resolutions, specifically timestamp tie-breakers where exact collision resolution guarantees no deadlocks.
4. **Error Handling/Robustness**: Simulates hostile network conditions (phantom messages, duplicated replies). The system proves it can swallow or handle malformed vectors without crashing.

### Why these tests matter
In a distributed computing environment, deadlocks or race conditions around a shared critical resource can trigger total systemic failure. By mapping exact test cases strictly to the distributed algorithm theories, we formally validate that the system will never grant simultaneous locks, confirming absolute V&V requirements for safe distributed execution.

## Usage

### Compilation
The codebase uses a standard GNAT project file and Makefile for simplicity. Ensure you have the `gnat` toolchain installed.

To build the simulation main program and test suites, run:
```bash
make all
