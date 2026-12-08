import Foundation

/// Finds room for chart labels without covering dots or other labels.
struct LabelLayout {
    var taken: [CGRect] = []

    mutating func reserve(_ p: CGPoint, _ r: CGFloat) { taken.append(CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)) }

    /// Tries spots around the dot, then further out, sliding labels inward at the edges. When everything is full,
    /// `always` settles for the spot that covers least.
    mutating func place(width w: CGFloat, height h: CGFloat, at p: CGPoint, gap: CGFloat, in size: CGSize, reach: Int = 1, always: Bool = false) -> CGRect? {
        guard size.width > w + 4, size.height > h else { return nil }
        let own = CGRect(x: p.x - gap + 1, y: p.y - gap + 1, width: gap * 2 - 2, height: gap * 2 - 2)
        var best: CGRect?, least = CGFloat.infinity
        for ring in 0..<reach {
            let g = gap + CGFloat(ring) * 10
            let spots = [(p.x - w / 2, p.y - g - h), (p.x - w / 2, p.y + g), (p.x + g, p.y - h / 2), (p.x - g - w, p.y - h / 2),
                         (p.x + g * 0.7, p.y - g * 0.7 - h), (p.x - g * 0.7 - w, p.y - g * 0.7 - h), (p.x + g * 0.7, p.y + g * 0.7), (p.x - g * 0.7 - w, p.y + g * 0.7)]
            for (x, y) in spots {
                let box = CGRect(x: min(max(x, 2), size.width - w - 2), y: min(max(y, 0), size.height - h), width: w, height: h)
                if box.intersects(own) { continue }
                var cover: CGFloat = 0
                for t in taken {
                    let o = t.intersection(box)
                    if !o.isNull { cover += o.width * o.height }
                }
                if cover < 0.01 { taken.append(box); return box }
                if cover < least { least = cover; best = box }
            }
        }
        guard always, let b = best else { return nil }
        taken.append(b)
        return b
    }
}
