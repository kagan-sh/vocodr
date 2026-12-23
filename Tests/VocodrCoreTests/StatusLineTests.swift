import Testing
import VocodrCore

struct StatusLineTests {
    @Test func dictationStateWinsOverVoiceState() {
        let failed = StatusLine(
            dictation: .failed("No microphone."), voice: .failed("Voice broke"), notice: nil, isSpeaking: true)
        #expect(failed.text == "No microphone.")
        #expect(failed.dot == nil)

        let listening = StatusLine(dictation: .recording, voice: .ready, notice: nil, isSpeaking: true)
        #expect(listening.text == "Listening")
        #expect(listening.dot == .busy)

        let starting = StatusLine(dictation: .starting, voice: .loading, notice: nil, isSpeaking: false)
        #expect(starting.text == "Listening")
        #expect(starting.dot == .busy)

        let transcribing = StatusLine(dictation: .transcribing, voice: .ready, notice: nil, isSpeaking: false)
        #expect(transcribing.text == "Transcribing…")
        #expect(transcribing.dot == .busy)

        let sending = StatusLine(dictation: .sending(2), voice: .ready, notice: nil, isSpeaking: false)
        #expect(sending.text == "Sending…")
        #expect(sending.dot == .busy)

        let notice = StatusLine(
            dictation: .notice("Heard nothing."), voice: .failed("Voice broke"), notice: nil, isSpeaking: false)
        #expect(notice.text == "Heard nothing.")
        #expect(notice.dot == .ready)
    }

    @Test func voiceStateShowsWhenDictationIsIdle() {
        let failed = StatusLine(dictation: .ready, voice: .failed("No voice."), notice: nil, isSpeaking: false)
        #expect(failed.text == "Voice: No voice.")
        #expect(failed.dot == nil)

        let loading = StatusLine(dictation: .loading, voice: .loading, notice: nil, isSpeaking: false)
        #expect(loading.text == "Loading…")
        #expect(loading.dot == nil)

        let speaking = StatusLine(dictation: .ready, voice: .ready, notice: "Fallback.", isSpeaking: true)
        #expect(speaking.text == "Speaking")
        #expect(speaking.dot == .busy)

        let fallback = StatusLine(
            dictation: .ready, voice: .ready, notice: "Using Kokoro: Caramel is not downloaded", isSpeaking: false)
        #expect(fallback.text == "Using Kokoro: Caramel is not downloaded")
        #expect(fallback.dot == .ready)

        let ready = StatusLine(dictation: .ready, voice: .ready, notice: nil, isSpeaking: false)
        #expect(ready.text == "Ready")
        #expect(ready.dot == .ready)
    }

    @Test(arguments: [VoicePhase.ready, .loading, .failed("No voice.")])
    func mutedShowsUnlessTheVoiceSpeaks(voice: VoicePhase) {
        let muted = StatusLine(dictation: .ready, voice: voice, notice: nil, isSpeaking: false, isMuted: true)
        #expect(muted.text == "Muted")
        let speaking = StatusLine(dictation: .ready, voice: .ready, notice: nil, isSpeaking: true, isMuted: true)
        #expect(speaking.text == "Speaking")
    }

    @Test func startingAndRecordingShareTheSameHeaderKey() {
        let starting = StatusLine(dictation: .starting, voice: .ready, notice: nil, isSpeaking: false)
        let recording = StatusLine(dictation: .recording, voice: .ready, notice: nil, isSpeaking: false)
        #expect(starting == recording)
        #expect(Set([starting, recording]).count == 1)
    }
}
