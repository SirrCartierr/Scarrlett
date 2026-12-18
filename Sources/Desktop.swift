enum Control: Sendable {
  case previous, toggle, next
  case seek(Double)
  case volume(Int)
  case shuffle(Bool)
  case loop(Bool)
}

