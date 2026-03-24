# ChainBallot

**ChainBallot** is a decentralized governance voting protocol built in Clarity.
It enables token-based proposal creation, voting, and execution using snapshot-based weighting.

---

## Features

* Proposal creation with minimum voting power
* Snapshot-based voting (prevents manipulation)
* Yes / No / Abstain voting system
* One vote per address per proposal
* Block-based voting periods
* Early close with quorum
* On-chain result calculation
* Admin-controlled execution (enact/reject)

---

## Contract Structure

### Core Maps

* **proposals**

  * Stores proposal metadata and vote tallies

* **ballots**

  * Tracks individual votes per user

---

## Proposal Lifecycle

1. **Open Proposal**

   * Must meet minimum token weight
   * Voting period is defined in blocks

2. **Voting Phase**

   * Users vote with snapshot weight
   * Options:

     * `u1` → Yes
     * `u2` → No
     * `u3` → Abstain

3. **Close Voting**

   * Automatically after block height
   * Or early via quorum

4. **Final Decision**

   * Admin enacts or rejects

---

## Public Functions

### Governance

* `open-proposal`
* `vote`
* `close-voting`
* `early-close`

### Execution

* `enact`
* `reject`

---

## Read-Only Functions

* `get-proposal`
* `get-ballot`
* `get-proposal-state`
* `voting-open`
* `get-results`

---

## Voting Mechanics

* Voting weight is passed externally (snapshot-based)
* Prevents flash-loan or balance manipulation
* Each address can only vote once per proposal

---

## Result Format

`get-results` returns:

* raw vote counts
* percentages in **basis points (bps)**

  * 10,000 = 100%

---

## Security Considerations

* No double voting
* Snapshot-based weights prevent manipulation
* Proposal state strictly enforced
* Admin-only execution stage

---

## Notes

* This contract assumes:

  * External token contract provides balances
  * Snapshot logic handled off-chain or upstream

---

## Future Improvements

* On-chain token integration
* Quorum enforcement in `enact`
* Delegated voting
* Proposal execution hooks