import CoreGraphics

public enum MenuPlacement {
    public static func submenuTop(rowTop: CGFloat, height: CGFloat, windowHeight: CGFloat, margin: CGFloat,
                                  inset: CGFloat) -> CGFloat {
        max(margin, min(rowTop - inset, windowHeight - height - margin))
    }

    public static func submenuLeft(row: ClosedRange<CGFloat>, width: CGFloat, windowWidth: CGFloat, margin: CGFloat,
                                   gap: CGFloat) -> CGFloat {
        let right = row.upperBound + gap
        let left = row.lowerBound - gap - width
        guard right + width + margin > windowWidth else { return right }
        return left >= margin ? left : max(margin, windowWidth - width - margin)
    }
}
