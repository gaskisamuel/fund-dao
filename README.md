
This project prioritizes simplicity, correctness, and clarity:
- Single Clarity contract (no cross-contract calls, no traits)
- Clean governance: one-member-one-vote, quorum, timeboxed voting
- Explicit STX deposit and treasury payout via proposals

## Features

- Membership registry (open enrollment or invite-only via owner gate)
- STX deposits tracked per member and total
- Proposals to grant STX from the treasury (with description, amount, recipient)
- Voting with tallies, quorum enforcement, time window, and execution
- Admin controls: toggle membership-open, set governance params (quorum, voting window, max active proposals)
- Transparent read-only views for all core state

## Concepts

- Member: a principal registered in the DAO
- Treasury: contract’s STX balance (from deposits)
- Proposal: request to transfer STX to a recipient, approved by majority with quorum
- Quorum: minimum number of votes required for proposal to be valid
- Voting window: block height range in which votes are accepted

## Key Parameters

- Voting window (in blocks) — default 144 blocks (~24h on Bitcoin L2 cadence assumptions; adjust as needed)
- Min quorum (count of votes) — default 3
- Max active proposals — default 50

## Workflow

1) Register membership
2) Deposit STX into treasury
3) Create a grant proposal (amount + recipient + description hash)
4) Vote yes/no while voting is open
5) Finalize; if approved and quorum reached, funds are sent from treasury to recipient

## Development

- Create contract scaffolding: `clarinet contract new fund-dao`
- Check contracts: `clarinet check`
- Run tests: `npm test` (scaffolded; add tests as needed)

## Safety and Notes

- No external/cross-contract calls; STX only
- STX transfers are performed using `stx-transfer?` and `as-contract` where appropriate
- Proposal execution is idempotent and guarded to run exactly once
- Parameters can be adjusted by the contract owner (deployer) to respond to community needs

## Files

- `contracts/fund-dao.clar` — main contract
- `Clarinet.toml`, `package.json` — project configuration
- `settings/` — network configurations
- `docs/` — PR templates (created after initial implementation)

## License

MIT
