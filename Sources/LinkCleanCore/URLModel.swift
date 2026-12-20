import CORT
import Foundation

public struct ModelError: Error, CustomStringConvertible {
    public let description: String
}

/// browser-guard's url_cleaner on the ONNX Runtime C API: one row per query parameter,
/// P(tracking_or_fingerprint) per row. Not thread-safe (the tokenizer caches); keep it in one actor.
public final class URLModel {
    // Must match browser-guard's build_datasets.py and train.py exactly.
    static let urlChars = 200, valueChars = 60, maxTokens = 128

    public let threshold: Double
    let tokenizer: Tokenizer
    private let api: UnsafePointer<OrtApi>
    private var env: OpaquePointer?, session: OpaquePointer?, memory: OpaquePointer?
    private let inputNames = [UnsafePointer(strdup("input_ids")), UnsafePointer(strdup("attention_mask"))]
    private let outputNames = [UnsafePointer(strdup("logits"))]

    /// `directory` holds url_cleaner.onnx, tokenizer.json and guard.json from Lucasgitguy-co/browser-guard.
    public init(directory: URL, threads: Int32 = 4) throws {
        guard let api = OrtGetApiBase()?.pointee.GetApi(UInt32(ORT_API_VERSION)) else {
            throw ModelError(description: "ONNX Runtime \(ORT_API_VERSION) is not available")
        }
        self.api = api
        tokenizer = try Tokenizer(file: directory.appending(path: "tokenizer.json"))
        struct Guard: Decodable { let strict_threshold: Double }
        threshold = try JSONDecoder().decode(Guard.self, from: Data(contentsOf: directory.appending(path: "guard.json"))).strict_threshold

        let a = api.pointee
        try check(a.CreateEnv(ORT_LOGGING_LEVEL_WARNING, "linkclean", &env))
        var options: OpaquePointer?
        try check(a.CreateSessionOptions(&options))
        defer { a.ReleaseSessionOptions(options) }
        try check(a.SetIntraOpNumThreads(options, threads))
        try check(a.SetSessionGraphOptimizationLevel(options, ORT_ENABLE_ALL))
        try check(a.CreateSession(env, directory.appending(path: "url_cleaner.onnx").path, options, &session))
        try check(a.CreateCpuMemoryInfo(OrtArenaAllocator, OrtMemTypeDefault, &memory))
    }

    deinit {
        let a = api.pointee
        a.ReleaseMemoryInfo(memory)
        a.ReleaseSession(session)
        a.ReleaseEnv(env)
        (inputNames + outputNames).forEach { free(UnsafeMutablePointer(mutating: $0)) }
    }

    /// [CLS] "[URL] <url>" " [PARAM] k=v" [SEP]; only the URL part is cut, so the pair always survives.
    func input(url: String, key: String, value: String) -> [Int] {
        let param = tokenizer.encode(" [PARAM] \(key)=\(String(value.unicodeScalars.prefix(Self.valueChars)))").prefix(Self.maxTokens / 2)
        let head = tokenizer.encode("[URL] \(String(url.unicodeScalars.prefix(Self.urlChars)))").prefix(Self.maxTokens - 2 - param.count)
        return [tokenizer.cls] + head + param + [tokenizer.sep]
    }

    /// Probability that each parameter is tracking. One run per parameter, so a score never depends on
    /// the other parameters in the link or their padding.
    // FP32 on purpose: the INT8 file scored 91 of 505 test parameters differently on GitHub's Apple
    // silicon runners (by up to 0.99) than on an M4, because ONNX Runtime picks INT8 kernels by CPU.
    public func scores(url: String, params: [(key: String, value: String)]) throws -> [Double] {
        try params.map { try probabilities([input(url: url, key: $0.key, value: $0.value)])[0] }
    }

    func probabilities(_ batch: [[Int]]) throws -> [Double] {
        guard let len = batch.map(\.count).max(), len > 0 else { return [] }
        var ids = [Int64](repeating: Int64(tokenizer.pad), count: batch.count * len)
        var mask = [Int64](repeating: 0, count: batch.count * len)
        for (i, row) in batch.enumerated() {
            for (j, t) in row.enumerated() {
                ids[i * len + j] = Int64(t)
                mask[i * len + j] = 1
            }
        }
        var shape: [Int64] = [Int64(batch.count), Int64(len)]
        let a = api.pointee
        var inputs: [OpaquePointer?] = [nil, nil]
        var output: OpaquePointer?
        defer { (inputs + [output]).forEach { a.ReleaseValue($0) } }
        // ORT reads ids and mask in place, so Run happens while both buffers are pinned
        return try ids.withUnsafeMutableBytes { idBytes in
            try mask.withUnsafeMutableBytes { maskBytes in
                try tensor(idBytes, shape: &shape, into: &inputs[0])
                try tensor(maskBytes, shape: &shape, into: &inputs[1])
                try check(a.Run(session, nil, inputNames, inputs, 2, outputNames, 1, &output))
                var raw: UnsafeMutableRawPointer?
                try check(a.GetTensorMutableData(output, &raw))
                guard let logits = raw?.assumingMemoryBound(to: Float.self) else { throw ModelError(description: "no logits") }
                return (0..<batch.count).map { 1 / (1 + exp(Double(logits[$0 * 2] - logits[$0 * 2 + 1]))) }
            }
        }
    }

    private func tensor(_ bytes: UnsafeMutableRawBufferPointer, shape: inout [Int64], into value: inout OpaquePointer?) throws {
        try check(api.pointee.CreateTensorWithDataAsOrtValue(memory, bytes.baseAddress, bytes.count, &shape, shape.count,
                                                             ONNX_TENSOR_ELEMENT_DATA_TYPE_INT64, &value))
    }

    private func check(_ status: OpaquePointer?) throws {
        guard let status else { return }
        let message = api.pointee.GetErrorMessage(status).map { String(cString: $0) } ?? "ONNX Runtime error"
        api.pointee.ReleaseStatus(status)
        throw ModelError(description: message)
    }
}
