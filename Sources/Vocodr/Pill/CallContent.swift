import AppKit
import SwiftUI
import VocodrCore

private struct LockedAppIcon: View {
    let processID: Int32

    var body: some View {
        Image(nsImage: NSRunningApplication(processIdentifier: processID)?.icon ?? NSImage())
            .resizable()
            .frame(width: 22, height: 22)
            .overlay(alignment: .bottomTrailing) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 6.5, weight: .bold))
                    .foregroundStyle(Color(hex: 0x0B241D))
                    .frame(width: 12, height: 12)
                    .background(Color(hex: 0x34B37E), in: .circle)
                    .overlay(Circle().strokeBorder(Color(hex: 0x0B241D), lineWidth: 1.5))
                    .offset(x: 3, y: 3)
            }
            .accessibilityHidden(true)
    }
}

struct CallContent: View {
    private static let emerald = Color(hex: 0x34B37E)

    let phase: CallPhase
    let notice: String?
    let lock: LockName?
    let speaking: SpeakingState?
    let meter: LevelMeter
    let announcement: String?
    let annotation: AnnotationStatus

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                if let lock {
                    LockedAppIcon(processID: lock.processID)
                } else {
                    Circle().fill(Self.emerald).frame(width: 8, height: 8).accessibilityHidden(true)
                }
                if phase == .thinking {
                    ProgressView()
                        .controlSize(.small)
                } else if phase == .muted {
                    Image(systemName: "mic.slash.fill").foregroundStyle(Pedal.ember)
                } else {
                    Wave(meter: meter, tint: Self.emerald, bars: 8)
                }
                if let name = speakerName {
                    Text(name)
                        .foregroundStyle(speakerAccent)
                        .lineLimit(1)
                        .truncationMode(.tail)
                } else {
                    Text(label)
                        .foregroundStyle(Pedal.cream)
                        .fixedSize()
                }
                if annotation.isDrawing {
                    AnnotationBadge(label: AnnotationText.draw, systemImage: "pencil.tip")
                }
                if let photos = annotation.photoLabel {
                    AnnotationBadge(label: photos)
                    if let undo = annotation.undoLabel {
                        AnnotationBadge(label: undo)
                    }
                }
                if annotation.isDrawing {
                    AnnotationBadge(label: AnnotationText.escape(sends: phase == .capturing))
                } else {
                    EscKey()
                }
            }
            if let notice {
                Text(notice).font(.caption).foregroundStyle(Pedal.cream.opacity(0.85)).lineLimit(2)
            }
        }
        .padding(.vertical, 6)
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(announcement ?? "Call mode")
        .accessibilityHint(lock == nil ? "Click to lock to the focused field." : "Click to unlock and follow focus.")
    }

    private var speakerName: String? {
        guard phase == .speaking else { return nil }
        return speaking?.speaker.from
    }

    private var speakerAccent: Color {
        guard phase == .speaking, let hex = speaking?.speaker.resolvedColor else { return Pedal.cream }
        return Color(hex: hex.liftedForDarkSurface.rgb)
    }

    private var label: String {
        switch phase {
        case .listening: "Listening"
        case .capturing: "Hearing you"
        case .thinking: "Sending"
        case .speaking: "Speaking"
        case .muted: "Muted"
        }
    }
}
