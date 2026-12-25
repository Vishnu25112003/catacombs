class_name Intent
extends RefCounted
## One tick of what a fighter wants to do. Humans, bots and (later) network
## peers all produce this same object, so the simulation never reads input.

var move := Vector2.ZERO
var aim := Vector2.RIGHT
var fire := false
var throw_pot := false
var swap := false
var reload := false
var bash := false
