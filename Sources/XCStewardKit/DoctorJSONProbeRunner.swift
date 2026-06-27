// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 XCSteward Contributors

import Foundation

enum DoctorProbeFailure: Error {
    case timedOut
    case nonZeroExit
    case invalidJSON
}

final class DoctorJSONProbeRunner {
    let environment: AppEnvironment

    private var simulatorRuntimesProbeCache: Result<[CoreSimulatorRuntimeProbe], DoctorProbeFailure>?

    init(environment: AppEnvironment) {
        self.environment = environment
    }

    func runSimulatorRuntimesProbe() throws -> Result<[CoreSimulatorRuntimeProbe], DoctorProbeFailure> {
        if let simulatorRuntimesProbeCache {
            return simulatorRuntimesProbeCache
        }

        let result = try simulatorRuntimesProbe(timeout: 10)
        let finalResult: Result<[CoreSimulatorRuntimeProbe], DoctorProbeFailure>
        switch result {
        case .success:
            finalResult = result
        case .failure:
            finalResult = try simulatorRuntimesProbe(timeout: 20)
        }

        simulatorRuntimesProbeCache = finalResult
        return finalResult
    }

    private func simulatorRuntimesProbe(timeout: TimeInterval) throws -> Result<[CoreSimulatorRuntimeProbe], DoctorProbeFailure> {
        switch try runDecodableJSONProbe(
            CoreSimulatorRuntimeListProbe.self,
            tool: "xcrun",
            arguments: ["simctl", "list", "runtimes", "--json"],
            timeout: timeout
        ) {
        case .success(let probe):
            return .success(probe.runtimes)
        case .failure(let failure):
            return .failure(failure)
        }
    }

    func runDecodableJSONProbe<T: Decodable>(
        _ type: T.Type,
        tool: String,
        arguments: [String],
        environment environmentOverrides: [String: String] = [:],
        workingDirectory: URL? = nil,
        timeout: TimeInterval
    ) throws -> Result<T, DoctorProbeFailure> {
        let result = try environment.toolRunner.run(
            tool: tool,
            arguments: arguments,
            environment: environmentOverrides,
            workingDirectory: workingDirectory,
            timeout: timeout
        )
        if result.timedOut {
            return .failure(.timedOut)
        }
        guard result.exitCode == 0 else {
            return .failure(.nonZeroExit)
        }
        guard let data = result.output.data(using: .utf8) else {
            return .failure(.invalidJSON)
        }
        do {
            return .success(try JSONDecoder().decode(type, from: data))
        } catch {
            return .failure(.invalidJSON)
        }
    }

    func runJSONProbe(
        tool: String,
        arguments: [String],
        environment environmentOverrides: [String: String] = [:],
        workingDirectory: URL? = nil,
        timeout: TimeInterval
    ) throws -> Result<[String: Any], DoctorProbeFailure> {
        let result = try environment.toolRunner.run(
            tool: tool,
            arguments: arguments,
            environment: environmentOverrides,
            workingDirectory: workingDirectory,
            timeout: timeout
        )
        if result.timedOut {
            return .failure(.timedOut)
        }
        guard result.exitCode == 0 else {
            return .failure(.nonZeroExit)
        }
        guard let data = result.output.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return .failure(.invalidJSON)
        }
        return .success(json)
    }
}
