import CoreGraphics
import Testing
@testable import Notch

@MainActor
struct ChargingGlowTests {
    private let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)
    private let notch = CGRect(x: 663, y: 950, width: 186, height: 32)

    @Test func runsFromTheBottomLeftCornerIntoTheNotch() {
        let path = ChargingGlow.path(in: screen, to: notch, inset: 1)
        var start: CGPoint?
        path.applyWithBlock { element in
            if start == nil { start = element.pointee.points[0] }
        }
        #expect(start == CGPoint(x: 1, y: 0))
        #expect(notch.contains(path.currentPoint))
    }

    @Test func followsTheLeftAndTopEdges() {
        let path = ChargingGlow.path(in: screen, to: notch, inset: 1)
        #expect(path.boundingBoxOfPath == CGRect(x: 1, y: 0, width: notch.midX - 1, height: 981))
        // Only along the edges: nothing passes through the middle of the screen.
        let stroke = path.copy(strokingWithWidth: 4, lineCap: .butt, lineJoin: .round, miterLimit: 1)
        #expect(stroke.contains(CGPoint(x: 1, y: 400)))
        #expect(stroke.contains(CGPoint(x: 300, y: 981)))
        #expect(!stroke.contains(CGPoint(x: 330, y: 490)))
    }

    /// The halo has to reach zero before the pictures end, or their border would show.
    @Test func theLightFadesToNothingWithinItsReach() {
        let halo = stride(from: 0, through: ChargingGlow.reach, by: 1).map { ChargingGlow.brightness(at: $0).halo }
        #expect(zip(halo, halo.dropFirst()).allSatisfy { $0 > $1 })
        #expect(halo.last == 0)
    }

    /// The corner's picture sits beside the straight edges, so the light has to agree where they meet.
    @Test func theCornerMeetsBothEdgesWithoutAStep() {
        let far = ChargingGlow.cornerRadius + (1 + ChargingGlow.cornerSpread) * ChargingGlow.reach
        for distance in stride(from: CGFloat(0.5), through: ChargingGlow.reach, by: 0.5) {
            #expect(abs(ChargingGlow.cornerDistance(far, distance) - distance) < 0.001)
            #expect(abs(ChargingGlow.cornerDistance(distance, far) - distance) < 0.001)
            // And where the curve starts, there's no jump either.
            let start = ChargingGlow.cornerRadius + (1 + ChargingGlow.cornerSpread) * distance
            #expect(abs(ChargingGlow.cornerDistance(start - 0.001, distance) - distance) < 0.01)
        }
    }

    @Test func theHaloIsRoundedAllTheWayIn() {
        for distance in stride(from: CGFloat(1), through: ChargingGlow.reach, by: 4) {
            let radius = ChargingGlow.cornerRadius + ChargingGlow.cornerSpread * distance
            // The middle of a rounded corner of that radius, starting `distance` in from both edges.
            let middle = distance + radius * (1 - CGFloat(0.5).squareRoot())
            #expect(abs(ChargingGlow.cornerDistance(middle, middle) - distance) < 0.001)
        }
        #expect(ChargingGlow.cornerDistance(0, 0) == 0)
    }

    @Test func theTailFadesInEvenStepsToFullBrightness() {
        var covered: CGFloat = 0
        let count = CGFloat(ChargingGlow.strands.count)
        for (index, strand) in ChargingGlow.strands.enumerated() {
            covered += strand.opacity * (1 - covered)
            #expect(abs(covered - CGFloat(index + 1) / count) < 0.0001)
            #expect(strand.frontLag < strand.tailLag)
        }
    }
}
