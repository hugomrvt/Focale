import Foundation
import ImageIO

@PhotoProcessing
func testPortableRecipes(_ engine: PortraitEngine) throws {
    let recipes = PortableRecipe.collection
    precondition(recipes.count == 10 && Set(recipes.map(\.style.name)).count == 10)
    let local = Adjustments(
        center: CGPoint(x: 0.1, y: 0.3), radial: true,
        strokes: [MaskStroke(sharp: true, diameter: 0.05, points: [.zero])],
        framing: Framing(ratio: .wide, turns: 1, straighten: 3, zoom: 140))
    var previews = Set<Data>()
    for recipe in recipes {
        let applied = recipe.applying(to: local)
        precondition(
            applied.center == local.center && applied.strokes == local.strokes && applied.framing == local.framing)
        let saved = try PortableRecipe(name: recipe.style.name, settings: applied).encoded()
        let read = try PortableRecipe.decode(saved)
        precondition(read == recipe)
        let file = String(decoding: saved, as: UTF8.self)
        for key in ["center", "strokes", "framing", "original", "sourceDigest", "fileURL"] {
            precondition(!file.contains("\"\(key)\""))
        }
        let preview = try engine.thumbnail(for: applied)
        previews.insert(preview.dataProvider!.data! as Data)
    }
    precondition(previews.count == recipes.count)
    var digital = Set<Data>()
    for camera in [CameraProfile.neutral, .pocketCCD, .nightCompact, .studioDigital] {
        let settings = Adjustments(portraitEnabled: false, development: Development(camera: camera))
        let saved = try PortableRecipe(name: camera.name, settings: settings).encoded()
        let restored = try PortableRecipe.decode(saved).applying(to: local)
        precondition(restored.development.camera == camera && restored.development.film == .neutral)
        digital.insert(try engine.thumbnail(for: restored).dataProvider!.data! as Data)
    }
    precondition(digital.count == 4)
    let png = try engine.contactSheet(Array(recipes.prefix(4)), for: local)
    let source = CGImageSourceCreateWithData(png as CFData, nil)!
    let image = CGImageSourceCreateImageAtIndex(source, 0, nil)!
    precondition(image.width > image.height && CGImageSourceGetType(source) as String? == "public.png")
    precondition((try? ContactSheet.png([])) == nil)
    var invalid = local
    invalid.development.curve = [0, 1]
    precondition((try? PortableRecipe(name: "Curve", settings: invalid)) == nil)
    precondition((try? PortableRecipe(name: "../test", settings: local)) == nil)
    precondition((try? PortableRecipe.decode(Data(repeating: 0, count: PortableRecipe.byteLimit + 1))) == nil)
    let valid = try recipes[0].encoded()
    var file = try JSONSerialization.jsonObject(with: valid) as! [String: Any]
    file["version"] = 99
    precondition((try? PortableRecipe.decode(JSONSerialization.data(withJSONObject: file))) == nil)
    file["version"] = 1
    var style = file["style"] as! [String: Any]
    style["aperture"] = -2
    file["style"] = style
    precondition((try? PortableRecipe.decode(JSONSerialization.data(withJSONObject: file))) == nil)
    print("Ten distinct looks, portable settings, input validation and contact sheet passed.")
}
