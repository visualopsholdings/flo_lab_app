import Foundation

func runTransform(transformJSON: String, inputJSON: String) -> String {
    let transformStr = std.string(transformJSON)
    let inputStr = std.string(inputJSON)
    let transformG = vops.Dict.parseString(transformStr, ".json")
    guard let transformG = transformG.value else {
        return "Error: Failed to parse transform JSON"
    }
    guard vops.Dict.getObject(transformG).value != nil else {
        return "Error: Transform is not an object"
    }
    let inputG = vops.Dict.parseString(inputStr, ".json")
    guard let inputG = inputG.value else {
        return "Error: Failed to parse input JSON"
    }
    var functions = vops.flo.Functions(transformG)
    var processor = vops.flo.Processor(&functions)
    var optInput = FloOptionalDictG()
    optInput.value = inputG
    let result = processor.transform(transformG, optInput)
    guard let result = result.value else {
        return "Error: No result"
    }
    return String(vops.Dict.toString(result, true, ".json"))
}
