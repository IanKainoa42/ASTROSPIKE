import Foundation
import Testing
@testable import ASTROSPIKECore

/// A host and a guest stepping the same inputs. The guest runs ahead, then a
/// stale host snapshot is rolled forward to the guest's tick. The guest's own
/// ship should still be where it predicted.
@Suite("Two-engine loopback")
struct TwoEngineLoopbackTests {
    @Test("A stale snapshot does not snap the guest's own ship")
    func staleSnapshotDoesNotSnapTheLocalShip() {
        let configuration = SimulationConfiguration()
        let arena = ArenaGeometry.standard(ballRadius: configuration.ballRadius)
        var host = SimulationEngine.testing()
        host.updateConfiguration(configuration)
        host.updateArena(arena)
        host.configureRoster(Seat.singles)
        host.beginPlay()
        host.followsHost = true

        var guest = SimulationEngine(state: host.state, configuration: configuration, arena: arena)
        guest.followsHost = true

        func input(_ seat: Seat, _ tick: UInt64) -> PlayerInput {
            switch seat {
            case .orange:
                PlayerInput(tick: tick, torque: 0.55, thrust: tick % 3 != 0)
            default:
                PlayerInput(tick: tick, torque: -0.25, thrust: tick % 4 == 0)
            }
        }

        func step(_ engine: inout SimulationEngine) {
            let tick = engine.state.tick
            var inputs: [Seat: PlayerInput] = [:]
            for seat in engine.state.ships.keys {
                inputs[seat] = input(seat, tick)
            }
            engine.step(inputs: inputs)
        }

        for _ in 0 ..< 80 {
            step(&host)
            step(&guest)
        }
        for _ in 0 ..< 24 {
            step(&guest)
        }

        let predicted = guest.state.ships[.orange]!.position
        let resolution = GuestRollForward.resolve(
            authoritative: host.state,
            predicted: guest.state,
            target: guest.state.tick,
            configuration: configuration,
            arena: arena,
            flownSeat: .orange,
            bots: [:],
            localInput: { input(.orange, $0) },
            remoteInput: { seat, tick in input(seat, tick) }
        )
        let corrected = resolution.state.ships[.orange]!.position
        let gap = predicted - corrected
        let distance = (gap.x * gap.x + gap.y * gap.y).squareRoot()
        #expect(distance < 0.001, "the ship snapped by \(distance)")
        #expect(resolution.localCorrection < 0.001)
    }
}
