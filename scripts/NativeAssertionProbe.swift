import Foundation

@main
enum NativeAssertionProbe {
    static func main() {
        let adapter = IOKitAssertion()
        let iterations = 50
        do {
            for _ in 0..<iterations { try verifyCycle(adapter) }
        } catch {
            FileHandle.standardError.write(Data("Prueba IOKit: \(error.localizedDescription)\n".utf8))
            exit(1)
        }
        print("\(iterations) ciclos IOKit: una PreventUserIdleSystemSleep propia activa, cero aserciones de pantalla propias y cero aserciones propias tras cada liberación.")
    }

    private static func verifyCycle(_ adapter: IOKitAssertion) throws {
        guard let baseline = IOKitAssertion.processAssertions(), baseline.isEmpty else {
            throw Failure("El proceso aislado no tiene una línea base sin aserciones legible.")
        }
        guard let id = adapter.acquire() else { throw Failure("Creación no confirmada.") }
        var released = false
        defer { if !released { _ = adapter.release(id) } }
        guard adapter.inspect(id) == .active,
              let current = IOKitAssertion.processAssertions(), current.count == 1,
              current[0][IOKitAssertion.typeKey] as? String == IOKitAssertion.assertionType,
              current[0][IOKitAssertion.nameKey] as? String == IOKitAssertion.assertionName else {
            throw Failure("La única aserción del proceso debe ser PreventUserIdleSystemSleep.")
        }
        guard adapter.release(id) else { throw Failure("Liberación no confirmada.") }
        released = true
        guard adapter.inspect(id) == .missing,
              let after = IOKitAssertion.processAssertions(), after.isEmpty else {
            throw Failure("No se confirmó la ausencia de aserciones propias tras liberar.")
        }
    }

    private struct Failure: LocalizedError, CustomStringConvertible {
        let description: String
        var errorDescription: String? { description }
        init(_ message: String) { description = message }
    }
}
