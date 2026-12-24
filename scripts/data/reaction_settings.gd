class_name ReactionSettings
extends RefCounted
## Reaction window tuning (GDD section 8).

## How long the opponent has to choose a reaction card before the window auto-passes.
const WINDOW_TIMEOUT_MS := 15000
## Each player has at most one reaction per opponent turn.
const MAX_REACTIONS_PER_TURN := 1
