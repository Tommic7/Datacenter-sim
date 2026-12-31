extends MachineArt
## An access point, seen as it hangs on the ceiling.
func front(p: Pen, _g: Game, _d: Dictionary, k: Dictionary) -> void: NetworkView.draw_puck(p, Vector2(W / 2, k.u * U / 2), k.u * U * 0.46, true)
func rear(p: Pen, g: Game, d: Dictionary, k: Dictionary) -> void: front(p, g, d, k)
