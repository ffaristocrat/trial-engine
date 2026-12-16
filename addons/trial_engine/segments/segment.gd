@abstract
class_name Segment
extends Control
## What every kind of segment does: begin, then finish once with an outcome.

signal finished(outcome: StringName, score: Dictionary)

## `config` is this segment's data, already checked.
## `ctx` reads state, applies effects, and finds content.
@abstract func begin(config: Dictionary, ctx: SegmentContext) -> void
