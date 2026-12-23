import SwiftUI
import ReplayKit
import AVFoundation

/// Shows the same picture as the floating window, so it can start from here.
struct LayerView: UIViewRepresentable {
    let layer: AVSampleBufferDisplayLayer
    func makeUIView(context: Context) -> Host { Host(layer) }
    func updateUIView(_ v: Host, context: Context) {}
    final class Host: UIView {
        let inner: CALayer
        init(_ l: CALayer) { inner = l; super.init(frame: .zero); layer.addSublayer(l); backgroundColor = .black }
        required init?(coder: NSCoder) { fatalError() }
        override func layoutSubviews() { super.layoutSubviews(); inner.frame = bounds }
    }
}

/// Apple's own "start broadcast" button, hidden; our big button taps it.
struct BroadcastPicker: UIViewRepresentable {
    let trigger: Int
    func makeUIView(context: Context) -> RPSystemBroadcastPickerView {
        let v = RPSystemBroadcastPickerView(frame: CGRect(x: 0, y: 0, width: 1, height: 1))
        v.preferredExtension = (Bundle.main.bundleIdentifier ?? "") + ".broadcast"
        v.showsMicrophoneButton = false
        v.alpha = 0.011
        return v
    }
    func updateUIView(_ v: RPSystemBroadcastPickerView, context: Context) {
        guard trigger > context.coordinator.last else { return }
        context.coordinator.last = trigger
        for case let b as UIButton in v.subviews { b.sendActions(for: .touchUpInside) }
    }
    func makeCoordinator() -> Coord { Coord() }
    final class Coord { var last = 0 }
}

struct ContentView: View {
    @EnvironmentObject var model: Model
    @EnvironmentObject var floating: FloatingSubtitles
    @State private var pick = 0
    @State private var copied = false

    let teal = Color(red: 0.10, green: 0.89, blue: 0.78)
    let pink = Color(red: 1, green: 0.24, blue: 0.55)

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    LayerView(layer: floating.layer)
                        .aspectRatio(1280.0 / 360.0, contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                    Text(model.status).font(.subheadline.bold()).foregroundColor(model.broadcasting ? teal : .secondary)

                    Button { pick += 1 } label: {
                        Label(model.broadcasting ? "إيقاف قراءة الشاشة" : "١. ابدأ قراءة الشاشة", systemImage: "record.circle")
                            .frame(maxWidth: .infinity).padding(.vertical, 16)
                    }
                    .buttonStyle(.borderedProminent).tint(teal).foregroundColor(.black).font(.title3.bold())
                    .background(BroadcastPicker(trigger: pick).frame(width: 1, height: 1))

                    Button { floating.toggle() } label: {
                        Label(floating.active ? "سكّر النافذة العائمة" : "٢. شغّل النافذة العائمة", systemImage: "pip")
                            .frame(maxWidth: .infinity).padding(.vertical, 14)
                    }
                    .buttonStyle(.bordered).tint(pink).font(.headline)
                    .disabled(!floating.supported)
                    if !floating.supported {
                        Text("جهازك ما يدعم النافذة العائمة. فعّلها من الإعدادات ← عام ← صورة داخل صورة.").font(.footnote).foregroundColor(.orange)
                    }

                    steps
                    settings
                    log
                }
                .padding()
            }
            .navigationBarHidden(true)
            .background(Color(Renderer.background).ignoresSafeArea())
        }
        .navigationViewStyle(.stack)
    }

    var header: some View {
        HStack {
            Image(systemName: "character.bubble.fill").font(.largeTitle).foregroundColor(teal)
            VStack(alignment: .leading) {
                Text("ترجمان").font(.largeTitle.bold())
                Text("ترجمة ألعاب PS Remote Play للعربي").font(.subheadline).foregroundColor(.secondary)
            }
        }
    }

    var steps: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("طريقة الاستخدام").font(.headline).foregroundColor(teal)
            ForEach(Array([
                "في اللعبة شغّل الترجمة الإنجليزية (Subtitles).",
                "اضغط «ابدأ قراءة الشاشة» واختر ترجمان، ثم «بدء البث». هذا يخلي التطبيق يشوف الشاشة.",
                "اضغط «شغّل النافذة العائمة»، وبعدين افتح PS Remote Play. النافذة تقعد فوق اللعبة، وتقدر تسحبها وتكبرها.",
                "كل ما يطلع نص بالإنجليزي (حوار، رسالة جوال، كتاب، مهمة) تطلع ترجمته في النافذة مع نوعه.",
            ].enumerated()), id: \.offset) { i, s in
                HStack(alignment: .top) {
                    Text("\(i + 1)").bold().frame(width: 26, height: 26).background(Circle().fill(teal)).foregroundColor(.black)
                    Text(s).font(.callout)
                }
            }
            Text("لإيقاف القراءة: اضغط الشريط الأحمر فوق الشاشة أو زر التسجيل في مركز التحكم.").font(.footnote).foregroundColor(.secondary)
        }
        .padding().background(RoundedRectangle(cornerRadius: 16).fill(Color.white.opacity(0.06)))
    }

    var settings: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("الإعدادات").font(.headline).foregroundColor(teal)
            HStack {
                Text("حجم الخط")
                Slider(value: $model.fontSize, in: 28...72, step: 2)
                Text("\(Int(model.fontSize))").monospacedDigit()
            }
            Toggle("أظهر النص الإنجليزي تحت الترجمة", isOn: $model.showEnglish)
        }
        .padding().background(RoundedRectangle(cornerRadius: 16).fill(Color.white.opacity(0.06)))
    }

    var log: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("سجل الترجمات").font(.headline).foregroundColor(teal)
                Spacer()
                Button(copied ? "تم النسخ" : "نسخ") { UIPasteboard.general.string = model.logText; copied = true }
                Button("مسح", role: .destructive) { model.clear() }
            }
            if model.items.isEmpty {
                Text("ما فيه ترجمات للحين.").foregroundColor(.secondary)
            }
            ForEach(Array(model.items.suffix(200).reversed().enumerated()), id: \.offset) { _, t in
                VStack(alignment: .leading, spacing: 4) {
                    Text(t.kind.label + ":").font(.caption.bold()).foregroundColor(teal)
                    if t.kind == .dialogue {
                        ForEach(Array(t.lines.enumerated()), id: \.offset) { _, u in
                            (Text(u.speaker.map { $0 + ": " } ?? "").foregroundColor(Color(Renderer.color(for: u.speaker ?? ""))).bold()
                             + Text(u.text))
                        }
                    } else {
                        Text(t.arabic)
                    }
                    Text(t.english).font(.caption).foregroundColor(.secondary)
                        .environment(\.layoutDirection, .leftToRight)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.vertical, 6)
                Divider()
            }
        }
        .padding().background(RoundedRectangle(cornerRadius: 16).fill(Color.white.opacity(0.06)))
    }
}
