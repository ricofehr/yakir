## ADDED Requirements

### Requirement: Containers can signal their own processes
On any node, including one whose kernel stacks the container's AppArmor profile on the
runtime's label, the processes of one container SHALL be able to signal and trace one another
under the default profile, and the default profile SHALL deny nothing cri-o's own default does
not deny.

#### Scenario: Signal between a container's processes
- **WHEN** a container started with the runtime's default profile and
  `allowPrivilegeEscalation: false` signals a child process
- **THEN** the signal is delivered and no AppArmor denial is logged

#### Scenario: PostgreSQL 18 initialises
- **WHEN** CloudNativePG bootstraps a PostgreSQL 18 cluster on the node
- **THEN** initdb completes and the cluster becomes healthy

#### Scenario: Replay
- **WHEN** the role runs again with the profile and drop-in in place
- **THEN** nothing changes and cri-o does not restart

#### Scenario: No stricter than cri-o's default
- **WHEN** a container under the default profile creates a user namespace as root
- **THEN** it succeeds, as under cri-o's built-in profile
