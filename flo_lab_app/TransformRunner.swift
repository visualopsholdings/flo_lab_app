import Foundation

enum DictLoader {
    static func load(url: URL) -> vops.DictG? {
        let parsed = vops.Dict.parseFile(std.string(url.path), false)
        return parsed.value
    }

    static func toText(_ dict: vops.DictG) -> String {
        String(vops.Dict.toString(dict, true, ".json"))
    }
}

func runTransform(transform: vops.DictG, input: vops.DictG?) -> (dict: vops.DictG?, error: String?) {
    guard vops.Dict.getObject(transform).value != nil else {
        return (nil, "Error: Transform is not an object")
    }
    var functions = vops.flo.Functions(transform)
    var processor = vops.flo.Processor(&functions)
    var optInput = FloOptionalDictG()
    if let input {
        optInput.value = input
    }
    let result = processor.transform(transform, optInput)
    guard let result = result.value else {
        return (nil, "Error: No result")
    }
    return (result, nil)
}
