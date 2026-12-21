import BeerKit
import Metal
import SceneKit
import SwiftUI
import UIKit

// COMPILE-PARKED (1.0.6, 3D hero glass): no Xcode on this machine. Written
// against the iOS 17 SDK; the `ios-build` workflow is the first compiler to
// see it. SceneKit is deprecated from iOS 26 in favour of RealityKit but still
// ships; RealityView needs iOS 18, and this app supports 17.

// The hero glass, rendered (Tim, 2026-12-19: "ik wil gerenderde 3d"). Only the
// disc on Home uses it; the feed, the map and the All drinks sheet keep the
// 2D `DrinkGlassView`, and the 2D palette and silhouettes stay the source of
// truth: every 3D glass is the 2D silhouette revolved around its axis.
//
// Cost rules: nothing renders while the glass is still (`rendersContinuously`
// only during a pour and its bubbles), no light casts shadows (the shadow is
// a baked texture on a plane), glass geometry is built once per shape and
// shared, and the liquid is rebuilt only while its level moves. The lazy
// pages in the hero keep at most two or three of these views alive.

// MARK: - View

/// One glass in 3D, filled to `level`, in a `size` square (the glass about
/// 80 % of its height). Falls back to the 2D drawing where there is no Metal
/// device (some CI simulators), so the screenshot rig always has a glass.
/// Decorative: the hero disc owns the VoiceOver element.
struct DrinkGlass3DView: View {
    let drink: Drink
    var level: Double
    var size: CGFloat = 72
    var headBoost: CGFloat = 1
    /// Beer bubbles rising in a full glass while idle. Off: they cost a
    /// continuously rendering view, and Home sits open in the pub for hours.
    var animatesIdle = false

    @Environment(\.colorScheme) private var colorScheme

    /// Off since 2026-12-19 (Tim, on build 51: "echt heel lelijk, totaal niet
    /// fotorealistisch"): live SceneKit with procedural geometry does not get
    /// near a rendered look. The hero shows the drawn glass again while
    /// pre-rendered artwork is made; the code stays for a device test later.
    static let enabled = false
    /// Checked once: a device without Metal never gets one later.
    static let canRender: Bool = enabled && MTLCreateSystemDefaultDevice() != nil

    var body: some View {
        Group {
            if Self.canRender {
                GlassSceneView(drink: drink, level: min(max(level, 0), 1), headBoost: headBoost,
                               isDark: colorScheme == .dark, animatesIdle: animatesIdle)
            } else {
                DrinkGlassView(drink: drink, level: level, size: size * 0.8, headBoost: headBoost)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// The SceneKit half. The scheme comes in as a value (`isDark`) rather than
/// being read from the view's traits, so a scheme change arrives as an
/// ordinary update.
private struct GlassSceneView: UIViewRepresentable {
    let drink: Drink
    let level: Double
    let headBoost: CGFloat
    let isDark: Bool
    let animatesIdle: Bool

    func makeCoordinator() -> GlassRig { GlassRig() }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView(frame: .zero, options: nil)
        view.backgroundColor = .clear
        view.isOpaque = false
        view.antialiasingMode = .multisampling4X
        view.rendersContinuously = false
        view.isPlaying = false
        view.autoenablesDefaultLighting = false
        view.allowsCameraControl = false
        // Touches belong to the hero page around it (tap to pour, swipe to page).
        view.isUserInteractionEnabled = false
        view.scene = context.coordinator.scene
        view.pointOfView = context.coordinator.cameraNode
        context.coordinator.view = view
        context.coordinator.apply(drink: drink, level: level, headBoost: headBoost,
                                  isDark: isDark, animatesIdle: animatesIdle, animated: false)
        return view
    }

    func updateUIView(_ view: SCNView, context: Context) {
        context.coordinator.apply(drink: drink, level: level, headBoost: headBoost,
                                  isDark: isDark, animatesIdle: animatesIdle, animated: true)
    }

    static func dismantleUIView(_ view: SCNView, coordinator: GlassRig) {
        coordinator.stop()
    }
}

// MARK: - Rig

/// One glass's scene and everything that moves in it.
@MainActor
private final class GlassRig {
    let scene = SCNScene()
    let cameraNode = SCNNode()
    weak var view: SCNView?

    private let glassNode = SCNNode()
    private let liquidNode = SCNNode()
    private let foamNode = SCNNode()
    private let bubbleNode = SCNNode()
    private let shadowNode = SCNNode()
    private let bubbles = SCNParticleSystem()
    private let liquidMaterial = GlassRig.material(roughness: 0.15)
    private let liquidTopMaterial = GlassRig.material(roughness: 0.15)
    private let foamMaterial = GlassRig.material(roughness: 0.9)

    private var shape: GlassShape?
    private var drink: Drink?
    private var isDark: Bool?
    private var headBoost: CGFloat = 1
    private var idleBubbles = false

    /// The silhouette revolved: outer radius by height, top to bottom.
    private var profile: [(y: CGFloat, r: CGFloat)] = []
    private var topY: CGFloat = 1
    private var floorY: CGFloat = 0

    /// The level on screen, and the one it is heading to.
    private var shownLevel: Double = 0
    private var targetLevel: Double = 0
    private var fromLevel: Double = 0
    private var animationStart: CFTimeInterval = 0
    private var link: CADisplayLink?
    private let ticker = FrameTicker()
    private var awakeToken = 0

    private static let wall: CGFloat = 0.02
    private static let pourDuration: CFTimeInterval = 0.35

    init() {
        ticker.rig = self
        scene.background.contents = UIColor.clear
        scene.lightingEnvironment.contents = Glass3DAssets.environment
        scene.lightingEnvironment.intensity = 1.2

        // Camera: a little above the rim, looking down 12 degrees so the
        // opening reads as an ellipse; the glass (1 unit tall) fills about
        // 80 % of the view: 1.25 = 2 * distance * tan(14 degrees).
        let camera = SCNCamera()
        camera.fieldOfView = 28
        camera.zNear = 0.1
        camera.zFar = 20
        cameraNode.camera = camera
        let distance: Float = 2.51
        let tilt: Float = 12 * .pi / 180
        cameraNode.position = SCNVector3(0, 0.5 + distance * sin(tilt), distance * cos(tilt))
        cameraNode.look(at: SCNVector3(0, 0.5, 0))
        scene.rootNode.addChildNode(cameraNode)

        // Key light from the upper left, a soft fill from the right. Neither
        // casts shadows: the ground shadow is baked.
        let key = SCNNode()
        key.light = SCNLight()
        key.light?.type = .directional
        key.light?.intensity = 900
        key.light?.castsShadow = false
        key.eulerAngles = SCNVector3(-Float.pi / 4, -Float.pi / 6, 0)
        scene.rootNode.addChildNode(key)
        let fill = SCNNode()
        fill.light = SCNLight()
        fill.light?.type = .directional
        fill.light?.intensity = 300
        fill.light?.castsShadow = false
        fill.eulerAngles = SCNVector3(-0.2, Float.pi / 4, 0)
        scene.rootNode.addChildNode(fill)

        for material in [liquidMaterial, liquidTopMaterial] {
            material.transparencyMode = .dualLayer
            material.isDoubleSided = true
        }

        // The head: a cluster of flattened spheres in a unit disc, scaled to
        // the liquid's radius and the head's height on every layout.
        let spheres: [(x: Float, z: Float, y: Float, radius: CGFloat)] = [
            (0, 0, 0.10, 0.55),
            (0.60, 0.00, 0.05, 0.40), (0.30, 0.52, 0.08, 0.36), (-0.30, 0.52, 0.04, 0.42),
            (-0.60, 0.00, 0.07, 0.37), (-0.30, -0.52, 0.05, 0.41), (0.30, -0.52, 0.09, 0.34),
        ]
        for sphere in spheres {
            let geometry = SCNSphere(radius: sphere.radius)
            geometry.segmentCount = 16
            geometry.materials = [foamMaterial]
            let node = SCNNode(geometry: geometry)
            node.position = SCNVector3(sphere.x, sphere.y, sphere.z)
            foamNode.addChildNode(node)
        }

        bubbles.birthRate = 0
        bubbles.loops = true
        bubbles.particleLifeSpan = 1.2
        bubbles.particleSize = 0.012
        bubbles.particleColor = UIColor.white.withAlphaComponent(0.8)
        bubbles.particleImage = Glass3DAssets.dot
        bubbles.emittingDirection = SCNVector3(0, 1, 0)
        // The wobble: a narrow cone and a spread of speeds.
        bubbles.spreadingAngle = 6
        bubbles.particleVelocityVariation = 0.05
        bubbles.birthLocation = .volume
        bubbles.isLightingEnabled = false
        bubbles.blendMode = .alpha
        bubbleNode.addParticleSystem(bubbles)

        let shadow = SCNMaterial()
        shadow.lightingModel = .constant
        shadow.diffuse.contents = Glass3DAssets.shadow
        shadow.writesToDepthBuffer = false
        let plane = SCNPlane(width: 1, height: 1)
        plane.materials = [shadow]
        shadowNode.geometry = plane
        shadowNode.eulerAngles = SCNVector3(-Float.pi / 2, 0, 0)
        shadowNode.renderingOrder = -1

        for node in [shadowNode, glassNode, liquidNode, foamNode, bubbleNode] {
            scene.rootNode.addChildNode(node)
        }
    }

    // MARK: Updates

    func apply(drink: Drink, level: Double, headBoost: CGFloat, isDark: Bool,
               animatesIdle: Bool, animated: Bool) {
        let shapeChanged = shape != drink.glass
        if shapeChanged { build(drink.glass) }
        let repaint = self.drink?.liquid != drink.liquid || self.isDark != isDark
        if self.isDark != isDark {
            scene.lightingEnvironment.intensity = isDark ? 0.9 : 1.2
        }
        self.drink = drink
        self.isDark = isDark
        self.headBoost = headBoost
        if repaint { paint(drink.liquid, dark: isDark) }

        if shapeChanged || abs(level - targetLevel) > 0.0005 {
            let rising = level > shownLevel + 0.05
            targetLevel = level
            if animated && !shapeChanged {
                animateLevel()
                if rising { pourBubbles() }
            } else {
                shownLevel = level
                layoutLiquid()
            }
        } else {
            // The hero's head boost moves frame by frame during a pour.
            layoutFoam()
        }
        setIdleBubbles(animatesIdle && drink.family == .beer && targetLevel >= 0.99)
    }

    func stop() {
        link?.invalidate()
        link = nil
        bubbles.birthRate = 0
        view?.rendersContinuously = false
        view?.isPlaying = false
    }

    // MARK: Building

    private func build(_ glass: GlassShape) {
        shape = glass
        profile = DrinkGlassGeometry.profile(glass)
        topY = profile.first?.y ?? 1
        let bottomY = profile.last?.y ?? 0
        let base: CGFloat = (glass == .shot || glass == .tumbler) ? 0.06 : 0.03
        floorY = bottomY + base

        glassNode.childNodes.forEach { $0.removeFromParentNode() }
        let body = SCNNode(geometry: Glass3DAssets.glassGeometry(glass, profile: profile,
                                                                  wall: Self.wall, floorY: floorY))
        glassNode.addChildNode(body)
        var groundY = bottomY

        let ratio = DrinkGlassGeometry.widthRatio(glass)
        if let stem = DrinkGlassGeometry.stem(glass) {
            let top = 1 - stem.top
            let foot = 1 - stem.footY
            let column = SCNCylinder(radius: stem.halfWidth * ratio, height: top - foot)
            column.materials = [Glass3DAssets.glassMaterial]
            let columnNode = SCNNode(geometry: column)
            columnNode.position = SCNVector3(0, Float((top + foot) / 2), 0)
            glassNode.addChildNode(columnNode)
            let disc = SCNCylinder(radius: stem.footWidth / 2 * ratio, height: 0.012)
            disc.materials = [Glass3DAssets.glassMaterial]
            let discNode = SCNNode(geometry: disc)
            discNode.position = SCNVector3(0, Float(foot), 0)
            glassNode.addChildNode(discNode)
            groundY = foot - 0.006
        }

        switch glass {
        case .stein:
            // The handle: half a torus hung beside the mug, built as a tube
            // along a half circle in the plane facing the camera.
            let wallR = outerRadius(at: 0.53)
            var centres: [(x: CGFloat, y: CGFloat)] = []
            for step in 0...24 {
                let u = CGFloat.pi * CGFloat(step) / 24
                centres.append((x: wallR - 0.01 + 0.22 * sin(u), y: 0.53 + 0.23 * cos(u)))
            }
            let handle = SCNNode(geometry: Lathe.tube(centres, radius: 0.025))
            handle.geometry?.materials = [Glass3DAssets.glassMaterial]
            glassNode.addChildNode(handle)
        case .bottle:
            // Collar: a short ring wider than the neck; teat: a soft dome.
            let collar = SCNCylinder(radius: 0.14, height: 0.09)
            collar.materials = [Glass3DAssets.glassMaterial]
            let collarNode = SCNNode(geometry: collar)
            collarNode.position = SCNVector3(0, 0.745, 0)
            glassNode.addChildNode(collarNode)
            let teat = SCNSphere(radius: 0.07)
            teat.segmentCount = 24
            teat.materials = [Glass3DAssets.capMaterial]
            let teatNode = SCNNode(geometry: teat)
            teatNode.position = SCNVector3(0, 0.79, 0)
            teatNode.scale = SCNVector3(1, 2, 1)
            glassNode.addChildNode(teatNode)
        case .vaasje, .fluitje, .pint, .chalice, .tulip, .wine, .flute, .martini, .tumbler,
             .weizen, .shot, .highball, .tulp, .bolleke, .teku:
            break
        }

        // The baked ground shadow, a little wider than the foot.
        let footRadius = max(profile.last?.r ?? 0.2, DrinkGlassGeometry.stem(glass).map { $0.footWidth / 2 * ratio } ?? 0)
        shadowNode.scale = SCNVector3(Float(footRadius * 3), Float(footRadius * 1.6), 1)
        shadowNode.position = SCNVector3(0, Float(groundY) + 0.002, 0)

        // Bubbles start on the cavity floor.
        let floorRadius = max(innerRadius(at: floorY + 0.01) * 0.8, 0.02)
        bubbles.emitterShape = SCNCylinder(radius: floorRadius, height: 0.01)
        bubbleNode.position = SCNVector3(0, Float(floorY + 0.01), 0)
    }

    private func paint(_ liquid: Liquid, dark: Bool) {
        liquidMaterial.diffuse.contents = DrinkGlassPalette.uiLiquid(liquid, dark: dark)
        liquidTopMaterial.diffuse.contents = DrinkGlassPalette.uiLiquid(liquid, dark: dark, mix: 0.12)
        let clearish: Bool
        switch liquid {
        case .clear, .water: clearish = true
        case .amber, .copper, .hazy, .blond, .special, .stout, .red, .white, .rose,
             .orange, .bubbles, .whisky, .gold, .green, .cola, .milk: clearish = false
        }
        liquidMaterial.transparency = clearish ? 0.78 : 0.92
        liquidTopMaterial.transparency = clearish ? 0.78 : 0.92
        foamMaterial.diffuse.contents = DrinkGlassPalette.uiFoam(dark: dark)
    }

    // MARK: Level

    private func surfaceY(_ level: Double) -> CGFloat {
        floorY + (topY - 0.012 - floorY) * CGFloat(level)
    }

    private func layoutLiquid() {
        guard shownLevel > 0.01 else {
            liquidNode.isHidden = true
            foamNode.isHidden = true
            return
        }
        liquidNode.isHidden = false
        let surface = surfaceY(shownLevel)
        // A hair inside the inner wall, so the two never z-fight.
        let shrink: CGFloat = 0.003
        var points: [Lathe.Point] = []
        let top = max(innerRadius(at: surface) - shrink, 0)
        points.append((r: 0, y: surface))
        points.append((r: top, y: surface))
        points.append((r: top, y: surface))
        for row in profile where row.y < surface && row.y > floorY {
            points.append((r: max(row.r - Self.wall - shrink, 0), y: row.y))
        }
        let floor = max(innerRadius(at: floorY) - shrink, 0)
        points.append((r: floor, y: floorY))
        points.append((r: floor, y: floorY))
        points.append((r: 0, y: floorY))
        let geometry = Lathe.revolve(points, splitAfterFirstRing: true)
        geometry.materials = [liquidTopMaterial, liquidMaterial]
        liquidNode.geometry = geometry
        layoutFoam()
    }

    private func layoutFoam() {
        guard let drink, drink.hasHead, shownLevel > 0.05 else {
            foamNode.isHidden = true
            return
        }
        foamNode.isHidden = false
        let surface = surfaceY(shownLevel)
        let radius = innerRadius(at: surface)
        // The stout's head is the point of it: thicker, as in 2D.
        let thickness: CGFloat = drink.glass == .tulip ? 0.75 : 0.45
        foamNode.position = SCNVector3(0, Float(surface), 0)
        foamNode.scale = SCNVector3(Float(radius), Float(radius * thickness * headBoost), Float(radius))
    }

    private func animateLevel() {
        fromLevel = shownLevel
        animationStart = CACurrentMediaTime()
        if link == nil {
            let link = CADisplayLink(target: ticker, selector: #selector(FrameTicker.step(_:)))
            link.add(to: .main, forMode: .common)
            self.link = link
        }
        keepAwake(for: Self.pourDuration + 0.05)
    }

    /// One frame of the pour, eased out like `Theme.pour`.
    func frame(_ link: CADisplayLink) {
        let t = min((CACurrentMediaTime() - animationStart) / Self.pourDuration, 1)
        let eased = 1 - pow(1 - t, 3)
        shownLevel = fromLevel + (targetLevel - fromLevel) * eased
        layoutLiquid()
        if t >= 1 {
            link.invalidate()
            self.link = nil
        }
    }

    // MARK: Bubbles

    private func pourBubbles() {
        bubbles.particleVelocity = (surfaceY(targetLevel) - floorY) / 1.2 * 0.9
        bubbles.birthRate = 12
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(600))
            guard let self else { return }
            self.bubbles.birthRate = self.idleBubbles ? 3 : 0
        }
        // The last bubble needs its 1.2 s to rise.
        keepAwake(for: 0.6 + 1.2 + 0.1)
    }

    private func setIdleBubbles(_ on: Bool) {
        guard on != idleBubbles else { return }
        idleBubbles = on
        if on {
            bubbles.particleVelocity = (surfaceY(targetLevel) - floorY) / 1.2 * 0.9
            bubbles.birthRate = 3
            view?.isPlaying = true
            view?.rendersContinuously = true
        } else {
            bubbles.birthRate = 0
            keepAwake(for: 1.3)
        }
    }

    /// Renders every frame for a while, then goes back to drawing only on
    /// change. A later call extends the window; idle bubbles keep it open.
    private func keepAwake(for seconds: Double) {
        view?.isPlaying = true
        view?.rendersContinuously = true
        awakeToken += 1
        let token = awakeToken
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard let self, self.awakeToken == token, !self.idleBubbles else { return }
            self.view?.rendersContinuously = false
            self.view?.isPlaying = false
        }
    }

    // MARK: Profile lookups

    /// The outer radius at a height, interpolated between profile rows.
    private func outerRadius(at y: CGFloat) -> CGFloat {
        guard let first = profile.first, let last = profile.last else { return 0 }
        if y >= first.y { return first.r }
        if y <= last.y { return last.r }
        for index in 1..<profile.count where profile[index].y <= y {
            let upper = profile[index - 1]
            let lower = profile[index]
            let span = upper.y - lower.y
            let t = span > 0 ? (y - lower.y) / span : 0
            return lower.r + (upper.r - lower.r) * t
        }
        return last.r
    }

    private func innerRadius(at y: CGFloat) -> CGFloat {
        max(outerRadius(at: y) - Self.wall, 0)
    }

    private static func material(roughness: CGFloat) -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = .physicallyBased
        material.roughness.contents = roughness
        material.metalness.contents = 0.0
        return material
    }
}

/// The display link's target. A plain NSObject (the rig is a main-actor
/// class), and the link fires on the main run loop, which is what
/// `assumeIsolated` asserts. Weak, so a dismantled view's rig can go.
private final class FrameTicker: NSObject {
    weak var rig: GlassRig?

    @objc func step(_ link: CADisplayLink) {
        MainActor.assumeIsolated {
            rig?.frame(link)
        }
    }
}

// MARK: - Shared assets

/// Built once per launch and shared by every 3D glass.
@MainActor
private enum Glass3DAssets {
    /// Clear glass: mostly see-through, glossy, both faces drawn so the back
    /// wall shows through the front.
    static let glassMaterial: SCNMaterial = {
        let material = SCNMaterial()
        material.lightingModel = .physicallyBased
        material.diffuse.contents = UIColor.white
        material.transparency = 0.18
        material.transparencyMode = .dualLayer
        material.roughness.contents = 0.04
        material.metalness.contents = 0.0
        material.fresnelExponent = 1.8
        material.isDoubleSided = true
        material.writesToDepthBuffer = true
        material.readsFromDepthBuffer = true
        return material
    }()

    /// The baby bottle's teat: soft blue-white silicone.
    static let capMaterial: SCNMaterial = {
        let material = SCNMaterial()
        material.lightingModel = .physicallyBased
        material.diffuse.contents = UIColor(red: 0.86, green: 0.92, blue: 1.0, alpha: 1)
        material.transparency = 0.85
        material.roughness.contents = 0.5
        material.metalness.contents = 0.0
        return material
    }()

    private static var glassCache: [GlassShape: SCNGeometry] = [:]

    /// The glass as one solid of revolution: the cavity floor, up the inner
    /// wall, over the rim, down the outer wall, across the bottom.
    static func glassGeometry(_ glass: GlassShape, profile: [(y: CGFloat, r: CGFloat)],
                              wall: CGFloat, floorY: CGFloat) -> SCNGeometry {
        if let cached = glassCache[glass] { return cached }
        guard let top = profile.first, let bottom = profile.last else { return SCNGeometry() }
        let inner = profile
            .filter { $0.y > floorY }
            .map { (r: max($0.r - wall, 0), y: $0.y) }
        let floorRadius = inner.last?.r ?? 0

        var points: [Lathe.Point] = []
        points.append((r: 0, y: floorY))
        points.append((r: floorRadius, y: floorY))
        points.append((r: floorRadius, y: floorY))
        points.append(contentsOf: inner.reversed())
        points.append((r: max(top.r - wall, 0), y: top.y))
        points.append((r: top.r, y: top.y))
        points.append((r: top.r, y: top.y))
        points.append(contentsOf: profile.dropFirst().map { (r: $0.r, y: $0.y) })
        points.append((r: bottom.r, y: bottom.y))
        points.append((r: 0, y: bottom.y))

        let geometry = Lathe.revolve(points, splitAfterFirstRing: false)
        geometry.materials = [glassMaterial]
        glassCache[glass] = geometry
        return geometry
    }

    /// A studio sky for reflections: bright above, a horizon, dark ground,
    /// and one bright band near the top that the glass picks up as a glint.
    static let environment: UIImage = {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: 256, height: 128), format: format).image { context in
            let cg = context.cgContext
            let colours = [UIColor(white: 0.97, alpha: 1).cgColor,
                           UIColor(red: 0.78, green: 0.80, blue: 0.84, alpha: 1).cgColor,
                           UIColor(white: 0.22, alpha: 1).cgColor] as CFArray
            let locations: [CGFloat] = [0, 0.5, 1]
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                         colors: colours, locations: locations) {
                cg.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: 128), options: [])
            }
            cg.setFillColor(UIColor.white.cgColor)
            cg.fill(CGRect(x: 0, y: 18, width: 256, height: 8))
        }
    }()

    /// The ground shadow: black at 25 % in the middle, fading to nothing.
    static let shadow: UIImage = {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: CGSize(width: 128, height: 128), format: format).image { context in
            let colours = [UIColor.black.withAlphaComponent(0.25).cgColor,
                           UIColor.black.withAlphaComponent(0).cgColor] as CFArray
            let locations: [CGFloat] = [0, 1]
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                         colors: colours, locations: locations) {
                let centre = CGPoint(x: 64, y: 64)
                context.cgContext.drawRadialGradient(gradient, startCenter: centre, startRadius: 0,
                                                     endCenter: centre, endRadius: 64, options: [])
            }
        }
    }()

    /// A round bubble sprite.
    static let dot: UIImage = {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: CGSize(width: 16, height: 16), format: format).image { context in
            context.cgContext.setFillColor(UIColor.white.cgColor)
            context.cgContext.fillEllipse(in: CGRect(x: 1, y: 1, width: 14, height: 14))
        }
    }()
}

// MARK: - Lathe

/// Solids of revolution and tubes, as raw SceneKit geometry.
private enum Lathe {
    typealias Point = (r: CGFloat, y: CGFloat)
    static let segments = 48

    /// Revolves a profile (radius and height, in order along the surface)
    /// around the y axis. Normals come from the profile's direction, so the
    /// order of the points decides which side faces out: walk the outside of
    /// a solid downward and its inside upward. A repeated point makes a sharp
    /// edge. With `splitAfterFirstRing` the first band (a top disc) is its own
    /// element, so it can take its own material.
    static func revolve(_ points: [Point], splitAfterFirstRing: Bool) -> SCNGeometry {
        let count = points.count
        guard count >= 2 else { return SCNGeometry() }
        let ring = segments + 1
        var vertices: [SCNVector3] = []
        var normals: [SCNVector3] = []
        var uvs: [CGPoint] = []
        vertices.reserveCapacity(count * ring)
        normals.reserveCapacity(count * ring)
        uvs.reserveCapacity(count * ring)

        for index in 0..<count {
            let point = points[index]
            var previous = points[max(index - 1, 0)]
            var next = points[min(index + 1, count - 1)]
            // At a repeated point, look one side only: that is the sharp edge.
            if index + 1 < count, next.r == point.r, next.y == point.y { next = point }
            if index > 0, previous.r == point.r, previous.y == point.y { previous = point }
            var dr = next.r - previous.r
            var dy = next.y - previous.y
            if abs(dr) + abs(dy) < 1e-9 { dr = 0; dy = -1 }
            let length = sqrt(dr * dr + dy * dy)
            dr /= length
            dy /= length
            // Left-hand perpendicular of the walking direction.
            let normalR = -dy
            let normalY = dr
            for segment in 0...segments {
                let angle = 2 * CGFloat.pi * CGFloat(segment) / CGFloat(segments)
                let c = cos(angle)
                let s = sin(angle)
                vertices.append(SCNVector3(Float(point.r * c), Float(point.y), Float(point.r * s)))
                normals.append(SCNVector3(Float(normalR * c), Float(normalY), Float(normalR * s)))
                uvs.append(CGPoint(x: CGFloat(segment) / CGFloat(segments),
                                   y: CGFloat(index) / CGFloat(count - 1)))
            }
        }

        var first: [UInt32] = []
        var rest: [UInt32] = []
        for index in 0..<(count - 1) {
            for segment in 0..<segments {
                let a = UInt32(index * ring + segment)
                let b = a + 1
                let c = a + UInt32(ring)
                let d = c + 1
                let quad: [UInt32] = [a, b, c, b, d, c]
                if splitAfterFirstRing && index == 0 {
                    first.append(contentsOf: quad)
                } else {
                    rest.append(contentsOf: quad)
                }
            }
        }
        var elements: [SCNGeometryElement] = []
        if !first.isEmpty { elements.append(SCNGeometryElement(indices: first, primitiveType: .triangles)) }
        if !rest.isEmpty { elements.append(SCNGeometryElement(indices: rest, primitiveType: .triangles)) }
        return SCNGeometry(sources: [SCNGeometrySource(vertices: vertices),
                                     SCNGeometrySource(normals: normals),
                                     SCNGeometrySource(textureCoordinates: uvs)],
                           elements: elements)
    }

    /// A round tube of `radius` along a curve in the x-y plane (the plane the
    /// camera faces): the stein's handle. Ends are open; they sit in the mug.
    static func tube(_ centres: [(x: CGFloat, y: CGFloat)], radius: CGFloat) -> SCNGeometry {
        let count = centres.count
        guard count >= 2 else { return SCNGeometry() }
        let sides = 12
        let ring = sides + 1
        var vertices: [SCNVector3] = []
        var normals: [SCNVector3] = []
        for index in 0..<count {
            let previous = centres[max(index - 1, 0)]
            let next = centres[min(index + 1, count - 1)]
            var tx = next.x - previous.x
            var ty = next.y - previous.y
            let length = max(sqrt(tx * tx + ty * ty), 1e-9)
            tx /= length
            ty /= length
            // Ring basis: in-plane perpendicular, and straight out of the plane.
            let px = -ty
            let py = tx
            let centre = centres[index]
            for side in 0...sides {
                let angle = 2 * CGFloat.pi * CGFloat(side) / CGFloat(sides)
                let c = cos(angle)
                let s = sin(angle)
                let nx = px * c
                let ny = py * c
                let nz = s
                vertices.append(SCNVector3(Float(centre.x + radius * nx), Float(centre.y + radius * ny),
                                           Float(radius * nz)))
                normals.append(SCNVector3(Float(nx), Float(ny), Float(nz)))
            }
        }
        var indices: [UInt32] = []
        for index in 0..<(count - 1) {
            for side in 0..<sides {
                let a = UInt32(index * ring + side)
                let b = a + 1
                let c = a + UInt32(ring)
                let d = c + 1
                indices.append(contentsOf: [a, c, b, b, c, d])
            }
        }
        return SCNGeometry(sources: [SCNGeometrySource(vertices: vertices),
                                     SCNGeometrySource(normals: normals)],
                           elements: [SCNGeometryElement(indices: indices, primitiveType: .triangles)])
    }
}
