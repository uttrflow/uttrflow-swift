public import UttrflowCore

// The open-weight models the bake-off measures, and how each one is described.
/// How a model's weights were compressed.
public enum Quantisation: String, Sendable, Equatable, Codable {
    /// Weights rounded to 4 bits after training.
    case fourBit = "4-bit"
    /// Trained with the rounding in the loop, which recovers some of what plain 4-bit rounding costs.
    case fourBitQAT = "4-bit QAT"
    /// Weights rounded to 8 bits after training.
    case eightBit = "8-bit"
    /// Weights as trained, in bfloat16.
    case unquantised = "bf16"
}

/// An open-weight model that runs on the user's Mac, with the real download size, not an estimate.
public struct LocalModel: Sendable, Hashable, Codable {
    /// Repository identifier.
    public let identifier: String
    /// The commit the weights are fetched at, so an install a year from now is the install measured here.
    public let revision: String
    /// Family, as its makers name it.
    public let family: String
    /// Release within that family.
    public let version: String
    /// Parameters before quantisation, in billions.
    public let parameterBillions: Double
    /// How its weights were compressed.
    public let quantisation: Quantisation
    /// What the download actually weighs.
    public let downloadBytes: Int64
    /// Whether it handles languages beyond English, which is why a local model is here at all.
    public let isMultilingual: Bool

    /// Records one candidate exactly as its repository describes it.
    public init(
        identifier: String,
        revision: String,
        family: String,
        version: String,
        parameterBillions: Double,
        quantisation: Quantisation,
        downloadBytes: Int64,
        isMultilingual: Bool
    ) {
        self.identifier = identifier
        self.revision = revision
        self.family = family
        self.version = version
        self.parameterBillions = parameterBillions
        self.quantisation = quantisation
        self.downloadBytes = downloadBytes
        self.isMultilingual = isMultilingual
    }

    /// A short name for reports and logs. Never shown to a user.
    public var shortName: String {
        identifier.split(separator: "/").last.map(String.init) ?? identifier
    }

    /// How the family and release read together, e.g. "Gemma 3".
    public var displayName: String { "\(family) \(version)" }

    /// Parameter count as people write it, e.g. "1B", "3.8B".
    public var parameterLabel: String {
        parameterBillions == parameterBillions.rounded()
            ? "\(Int(parameterBillions))B"
            : String(format: "%.1fB", parameterBillions)
    }

    /// Whether this model can be asked to work in `language`.
    public func supports(_ language: LanguageCode) -> Bool {
        isMultilingual || language == .english
    }
}

extension LocalModel {
    /// The candidates measured in the bake-off, smallest first. See `Docs/bakeoff-method.md`.
    public static let candidates: [LocalModel] = [
        gemma3Small, qwen35Small, llama32, granite41, qwen3, ministral3, gemma3, qwen35, gemma4,
    ]

    /// Gemma 3 at 1B, the control: clean-up is a shallow task and this might be enough.
    public static let gemma3Small = LocalModel(
        identifier: "mlx-community/gemma-3-1b-it-qat-4bit",
        revision: "15fed4eafb456c6fcb2a1165f19ac609670ed14b",
        family: "Gemma", version: "3", parameterBillions: 1, quantisation: .fourBitQAT,
        downloadBytes: 770_000_000, isMultilingual: true
    )
    /// Llama 3.2 at 3B.
    public static let llama32 = LocalModel(
        identifier: "mlx-community/Llama-3.2-3B-Instruct-4bit",
        revision: "7f0dc925e0d0afb0322d96f9255cfddf2ba5636e",
        family: "Llama", version: "3.2", parameterBillions: 3, quantisation: .fourBit,
        downloadBytes: 1_820_000_000, isMultilingual: true
    )
    /// Qwen 3 at 4B.
    public static let qwen3 = LocalModel(
        identifier: "mlx-community/Qwen3-4B-Instruct-2507-4bit",
        revision: "50d427756c6b1b2fe0c0a10f67fbda1fc8e82c1b",
        family: "Qwen", version: "3 (2507)", parameterBillions: 4, quantisation: .fourBit,
        downloadBytes: 2_280_000_000, isMultilingual: true
    )
    /// Ministral 3 at 3B.
    public static let ministral3 = LocalModel(
        identifier: "mlx-community/Ministral-3-3B-Instruct-2512-4bit",
        revision: "a962dcb09eee4169c890e544c9eb938f1113fdee",
        family: "Ministral", version: "3 (2512)", parameterBillions: 3, quantisation: .fourBit,
        downloadBytes: 2_780_000_000, isMultilingual: true
    )
    /// Gemma 3 at 4B.
    public static let gemma3 = LocalModel(
        identifier: "mlx-community/gemma-3-4b-it-qat-4bit",
        revision: "3d9ef289111449933c22761961f16a5df237ce2a",
        family: "Gemma", version: "3", parameterBillions: 4, quantisation: .fourBitQAT,
        downloadBytes: 3_030_000_000, isMultilingual: true
    )

    /// Qwen 3.5 at 2B.
    public static let qwen35Small = LocalModel(
        identifier: "mlx-community/Qwen3.5-2B-MLX-4bit",
        revision: "93760be4f1f69842a46bc13dbdc0f19e291392a3",
        family: "Qwen", version: "3.5", parameterBillions: 2, quantisation: .fourBit,
        downloadBytes: 1_750_000_000, isMultilingual: true
    )
    /// Qwen 3.5 at 4B.
    public static let qwen35 = LocalModel(
        identifier: "mlx-community/Qwen3.5-4B-MLX-4bit",
        revision: "32f3e8ecf65426fc3306969496342d504bfa13f3",
        family: "Qwen", version: "3.5", parameterBillions: 4, quantisation: .fourBit,
        downloadBytes: 3_060_000_000, isMultilingual: true
    )
    /// Gemma 4 at E2B, which its makers size by its effective two billion parameters.
    public static let gemma4 = LocalModel(
        identifier: "mlx-community/gemma-4-E2B-it-qat-4bit",
        revision: "42f62737af7a9fd8c1d55d79666c1a217be4e2e2",
        family: "Gemma", version: "4", parameterBillions: 2, quantisation: .fourBitQAT,
        downloadBytes: 4_360_000_000, isMultilingual: true
    )

    /// Granite 4.1 at 3B.
    static let granite41 = LocalModel(
        identifier: "mlx-community/granite-4.1-3b-4bit",
        revision: "b1b476b5a17c46b7d6cd663b4a8ed44b66720aef",
        family: "Granite", version: "4.1", parameterBillions: 3, quantisation: .fourBit,
        downloadBytes: 2_130_000_000, isMultilingual: true
    )

    /// The model the app loads when configuration names none, or names one this build does not know.
    static let standard = gemma3

    /// The defaults key that names the app's model, by repository path or short name, e.g. `defaults write <bundle> LocalModel qwen3`.
    public static let configurationKey = "LocalModel"

    /// The model `name` configures, so a candidate of similar cost is swapped in without a code change.
    public static func configured(_ name: String?) -> LocalModel {
        name.flatMap(named) ?? standard
    }

    /// The short names that configuration and the bake-off accept, one for each candidate.
    private static let aliases: [String: LocalModel] = [
        "gemma3Small": gemma3Small,
        "llama32": llama32,
        "qwen3": qwen3,
        "ministral3": ministral3,
        "gemma3": gemma3,
        "qwen35Small": qwen35Small,
        "qwen35": qwen35,
        "gemma4": gemma4,
        "granite41": granite41,
    ]

    /// Every short name a model answers to, in alphabetical order.
    public static var catalogueNames: [String] { aliases.keys.sorted() }

    /// The candidate that answers to `identifier`, by repository path or short name.
    public static func named(_ identifier: String) -> LocalModel? {
        aliases[identifier]
            ?? candidates.first {
                $0.identifier == identifier || $0.shortName == identifier
            }
    }
}
