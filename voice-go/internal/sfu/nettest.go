package sfu

import (
	"context"
	"fmt"
	"math"
	"sync"
	"time"

	"github.com/pion/rtp"
	"github.com/pion/webrtc/v4"
)

// AudioTelemetry tracks real incoming WebRTC RTP packets from a user's microphone.
type AudioTelemetry struct {
	mu               sync.Mutex
	packetsReceived  int
	packetsLost      int
	bytesReceived    int64
	activeVoicePkts  int
	peakClientLevel  int
	peakRtpLevel     int
	initializedSeq   bool
	lastSeq          uint16
	initializedTrans bool
	lastTransit      int64
	jitter           float64 // RFC 3550 jitter in 48kHz timestamp units
	startedAt        time.Time
}

func (a *AudioTelemetry) Reset() {
	a.mu.Lock()
	defer a.mu.Unlock()
	a.packetsReceived = 0
	a.packetsLost = 0
	a.bytesReceived = 0
	a.activeVoicePkts = 0
	a.peakClientLevel = 0
	a.peakRtpLevel = 0
	a.initializedSeq = false
	a.initializedTrans = false
	a.jitter = 0
	a.startedAt = time.Now()
}

func (a *AudioTelemetry) RecordClientLevel(level int, speaking bool) {
	a.mu.Lock()
	defer a.mu.Unlock()
	if level > a.peakClientLevel {
		a.peakClientLevel = level
	}
	if speaking && level >= 4 {
		a.activeVoicePkts += 2
	}
}

func (a *AudioTelemetry) RecordRTPPacket(raw []byte) {
	var pkt rtp.Packet
	if err := pkt.Unmarshal(raw); err != nil {
		return
	}

	now48k := time.Now().UnixNano() * 48 / 1_000_000 // 48,000 Hz clock units

	a.mu.Lock()
	defer a.mu.Unlock()

	if a.startedAt.IsZero() {
		a.startedAt = time.Now()
	}

	a.packetsReceived++
	a.bytesReceived += int64(len(raw))

	// Sequence-number loss tracking
	if !a.initializedSeq {
		a.initializedSeq = true
		a.lastSeq = pkt.SequenceNumber
	} else {
		diff := int16(pkt.SequenceNumber - a.lastSeq)
		if diff > 1 && diff < 1000 {
			a.packetsLost += int(diff - 1)
		}
		if diff > 0 {
			a.lastSeq = pkt.SequenceNumber
		}
	}

	// RFC 3550 Interarrival Jitter (in 48kHz units -> /48.0 = milliseconds)
	transit := now48k - int64(pkt.Timestamp)
	if !a.initializedTrans {
		a.initializedTrans = true
		a.lastTransit = transit
	} else {
		d := transit - a.lastTransit
		if d < 0 {
			d = -d
		}
		a.lastTransit = transit
		a.jitter += (float64(d) - a.jitter) / 16.0
	}

	// Detect real voice energy from RFC 6464 audio-level header extension or Opus voice payload size
	voiceDetected := false
	for _, id := range pkt.GetExtensionIDs() {
		ext := pkt.GetExtension(id)
		if len(ext) == 1 {
			// RFC 6464: 1-bit V + 7-bit level in -dBov (0 = loudest, 127 = silence)
			vBit := (ext[0] & 0x80) != 0
			dbov := int(ext[0] & 0x7F)
			scaled := 0
			if dbov < 65 {
				scaled = ((65 - dbov) * 100) / 65
			}
			if scaled > a.peakRtpLevel {
				a.peakRtpLevel = scaled
			}
			if vBit && dbov < 54 {
				voiceDetected = true
			}
		}
	}

	// Fallback heuristic if header extension wasn't negotiated: Opus DTX/silence frames are tiny (<15B),
	// whereas active speech frames at 32-64kbps @ 20ms are typically 60..220 bytes.
	if !voiceDetected && len(pkt.Payload) >= 68 {
		voiceDetected = true
		if a.peakRtpLevel < 35 {
			a.peakRtpLevel = 35
		}
	}

	if voiceDetected {
		a.activeVoicePkts++
	}
}

type TelemetrySnapshot struct {
	PacketsReceived int     `json:"packetsReceived"`
	PacketsLost     int     `json:"packetsLost"`
	LossPct         float64 `json:"lossPct"`
	JitterMs        float64 `json:"jitterMs"`
	BitrateKbps     float64 `json:"bitrateKbps"`
	ActiveVoicePkts int     `json:"activeVoicePackets"`
	PeakLevel       int     `json:"peakLevel"`
	HeardClearly    bool    `json:"heardClearly"`
	PacketFlowOk    bool    `json:"packetFlowOk"`
}

func (a *AudioTelemetry) Snapshot() TelemetrySnapshot {
	a.mu.Lock()
	defer a.mu.Unlock()

	totalExpected := a.packetsReceived + a.packetsLost
	lossPct := 0.0
	if totalExpected > 0 {
		lossPct = (float64(a.packetsLost) * 100.0) / float64(totalExpected)
	}
	jitterMs := a.jitter / 48.0
	if jitterMs > 300 {
		jitterMs = 300
	}

	elapsedSec := time.Since(a.startedAt).Seconds()
	if elapsedSec < 0.5 {
		elapsedSec = 0.5
	}
	bitrateKbps := (float64(a.bytesReceived) * 8.0) / (elapsedSec * 1000.0)

	peak := a.peakRtpLevel
	if a.peakClientLevel > peak {
		peak = a.peakClientLevel
	}

	packetFlowOk := a.packetsReceived >= 20
	heardClearly := packetFlowOk && (a.activeVoicePkts >= 8 || a.peakClientLevel >= 6) && lossPct < 15.0

	return TelemetrySnapshot{
		PacketsReceived: a.packetsReceived,
		PacketsLost:     a.packetsLost,
		LossPct:         math.Round(lossPct*10) / 10,
		JitterMs:        math.Round(jitterMs*10) / 10,
		BitrateKbps:     math.Round(bitrateKbps*10) / 10,
		ActiveVoicePkts: a.activeVoicePkts,
		PeakLevel:       peak,
		HeardClearly:    heardClearly,
		PacketFlowOk:    packetFlowOk,
	}
}

type botSpec struct {
	ID          string
	DisplayName string
	Region      string
	AvatarColor string
	JoinDelay   time.Duration
	Notes       []toneNote
}

type toneNote struct {
	FreqHz   float64
	DurMs    int
	GapMs    int
	Harmonic float64
	Volume   float64
}

// RunBotDiagnosticTest orchestrates a 5-second multi-bot WebRTC test inside the user's test room.
// Three bots simulating remote nodes enter one by one, transmit real G.711 PCMU RTP audio streams
// over WebRTC UDP to the user, measure the user's incoming microphone RTP stream, and report back at 5s.
func (r *Room) RunBotDiagnosticTest(ctx context.Context, target *Peer) {
	bots := []botSpec{
		{
			ID:          "bot-orion-br",
			DisplayName: "🤖 Robô Orion [BR-SP]",
			Region:      "São Paulo • Brasil",
			AvatarColor: "#23A55A",
			JoinDelay:   220 * time.Millisecond,
			Notes: []toneNote{
				{FreqHz: 523.25, DurMs: 160, GapMs: 40, Harmonic: 0.25, Volume: 0.48}, // C5
				{FreqHz: 659.25, DurMs: 160, GapMs: 40, Harmonic: 0.25, Volume: 0.50}, // E5
				{FreqHz: 783.99, DurMs: 240, GapMs: 60, Harmonic: 0.20, Volume: 0.52}, // G5
				{FreqHz: 1046.50, DurMs: 300, GapMs: 0, Harmonic: 0.18, Volume: 0.50}, // C6
			},
		},
		{
			ID:          "bot-nova-us",
			DisplayName: "🤖 Robô Nova [US-East]",
			Region:      "Virgínia • EUA",
			AvatarColor: "#5865F2",
			JoinDelay:   1650 * time.Millisecond,
			Notes: []toneNote{
				{FreqHz: 440.00, DurMs: 140, GapMs: 50, Harmonic: 0.35, Volume: 0.48}, // A4
				{FreqHz: 440.00, DurMs: 140, GapMs: 50, Harmonic: 0.35, Volume: 0.48}, // A4
				{FreqHz: 659.25, DurMs: 220, GapMs: 40, Harmonic: 0.30, Volume: 0.52}, // E5
				{FreqHz: 880.00, DurMs: 320, GapMs: 0, Harmonic: 0.22, Volume: 0.52},  // A5
			},
		},
		{
			ID:          "bot-atlas-eu",
			DisplayName: "🤖 Robô Atlas [EU-DE]",
			Region:      "Frankfurt • Europa",
			AvatarColor: "#F0B232",
			JoinDelay:   3100 * time.Millisecond,
			Notes: []toneNote{
				{FreqHz: 587.33, DurMs: 130, GapMs: 30, Harmonic: 0.20, Volume: 0.48}, // D5
				{FreqHz: 739.99, DurMs: 130, GapMs: 30, Harmonic: 0.20, Volume: 0.50}, // F#5
				{FreqHz: 880.00, DurMs: 130, GapMs: 30, Harmonic: 0.20, Volume: 0.50}, // A5
				{FreqHz: 1174.66, DurMs: 340, GapMs: 0, Harmonic: 0.15, Volume: 0.52}, // D6
			},
		},
	}

	target.Telemetry.Reset()
	startTime := time.Now()

	_ = target.SendSignal("nettest_status", map[string]any{
		"phase":       "running",
		"durationSec": 5,
		"message":     "Sala de testes iniciada! Ouça os 3 robôs entrando e fale algo no seu microfone...",
	})

	type activeBot struct {
		spec   botSpec
		track  *webrtc.TrackLocalStaticRTP
		sender *webrtc.RTPSender
		ssrc   uint32
		seq    uint16
		ts     uint32
	}

	activeBots := make([]*activeBot, 0, len(bots))
	var botsMu sync.Mutex

	// Helper to broadcast synthetic + real participant roster to the target client
	emitRoster := func(speakingBotID string, level int) {
		snapshots := r.Snapshots()
		botsMu.Lock()
		for _, ab := range activeBots {
			isSpk := ab.spec.ID == speakingBotID
			lvl := 0
			if isSpk {
				lvl = level
			}
			snapshots = append(snapshots, ParticipantSnapshot{
				UserID:      ab.spec.ID,
				DisplayName: ab.spec.DisplayName,
				AvatarColor: ab.spec.AvatarColor,
				RoleColor:   ab.spec.AvatarColor,
				Muted:       false,
				Deafened:    false,
				Speaking:    isSpk,
				AudioLevel:  lvl,
			})
		}
		botsMu.Unlock()

		_ = target.SendSignal("room_state", map[string]any{
			"channelId":    r.ChannelID,
			"participants": snapshots,
		})
	}

	defer func() {
		botsMu.Lock()
		for _, ab := range activeBots {
			if ab.sender != nil && target.PC != nil {
				_ = target.PC.RemoveTrack(ab.sender)
			}
		}
		botsMu.Unlock()
	}()

	// Launch each bot on its staggered schedule during the 5-second test window
	for idx, spec := range bots {
		bSpec := spec
		botIndex := idx
		go func() {
			select {
			case <-ctx.Done():
				return
			case <-time.After(bSpec.JoinDelay):
			}

			target.mu.RLock()
			closed := target.closed
			pc := target.PC
			target.mu.RUnlock()
			if closed || pc == nil {
				return
			}

			track, err := webrtc.NewTrackLocalStaticRTP(
				webrtc.RTPCodecCapability{
					MimeType:  webrtc.MimeTypePCMU,
					ClockRate: 8000,
					Channels:  1,
				},
				"audio-"+bSpec.ID,
				"audio:"+bSpec.ID,
			)
			if err != nil {
				return
			}

			sender, err := pc.AddTrack(track)
			if err != nil {
				return
			}
			go r.drainRTCP(sender, nil)

			ab := &activeBot{
				spec:   bSpec,
				track:  track,
				sender: sender,
				ssrc:   uint32(0xB07000 + botIndex + 1),
				seq:    100,
				ts:     1600,
			}

			botsMu.Lock()
			activeBots = append(activeBots, ab)
			botsMu.Unlock()

			emitRoster("", 0)
			target.NegotiateFromServer()

			// Wait briefly for WebRTC SDP answer to settle before streaming bot audio frames
			select {
			case <-ctx.Done():
				return
			case <-time.After(160 * time.Millisecond):
			}

			_ = target.SendSignal("nettest_bot_action", map[string]any{
				"botId":       bSpec.ID,
				"displayName": bSpec.DisplayName,
				"region":      bSpec.Region,
				"action":      "speaking_tone",
				"text":        fmt.Sprintf("%s conectou de %s e está testando seu áudio!", bSpec.DisplayName, bSpec.Region),
			})

			emitRoster(bSpec.ID, 78)
			streamPCMUNotes(ctx, ab.track, &ab.seq, &ab.ts, ab.ssrc, bSpec.Notes)
			emitRoster("", 0)
		}()
	}

	// Wait until the 5.0-second diagnostic window completes
	remaining := 5*time.Second - time.Since(startTime)
	if remaining > 0 {
		select {
		case <-ctx.Done():
			return
		case <-time.After(remaining):
		}
	}

	snap := target.Telemetry.Snapshot()

	// Play short verdict chord over Bot 1's WebRTC audio track so the user hears completion via WebRTC too!
	botsMu.Lock()
	var leadBot *activeBot
	if len(activeBots) > 0 {
		leadBot = activeBots[0]
	}
	botsMu.Unlock()

	if leadBot != nil {
		var verdictNotes []toneNote
		if snap.HeardClearly {
			verdictNotes = []toneNote{
				{FreqHz: 523.25, DurMs: 90, GapMs: 20, Harmonic: 0.2, Volume: 0.45},
				{FreqHz: 659.25, DurMs: 90, GapMs: 20, Harmonic: 0.2, Volume: 0.45},
				{FreqHz: 1046.50, DurMs: 220, GapMs: 0, Harmonic: 0.2, Volume: 0.48},
			}
		} else {
			verdictNotes = []toneNote{
				{FreqHz: 392.00, DurMs: 140, GapMs: 40, Harmonic: 0.25, Volume: 0.45},
				{FreqHz: 329.63, DurMs: 220, GapMs: 0, Harmonic: 0.25, Volume: 0.45},
			}
		}
		emitRoster(leadBot.spec.ID, 65)
		streamPCMUNotes(ctx, leadBot.track, &leadBot.seq, &leadBot.ts, leadBot.ssrc, verdictNotes)
		emitRoster("", 0)
	}

	// Build each bot's spoken report in Portuguese
	botReports := make([]map[string]any, 0, len(bots))
	for i, b := range bots {
		var line string
		status := "ok"
		if snap.HeardClearly {
			switch i {
			case 0:
				line = fmt.Sprintf("Escutei você alto e claro! Recebi %d pacotes de voz com %.1f%% de perda.", snap.PacketsReceived, snap.LossPct)
			case 1:
				line = fmt.Sprintf("Sua voz chegou limpa e sem picotar aqui em %s (jitter de %.1f ms).", b.Region, snap.JitterMs)
			default:
				line = fmt.Sprintf("Áudio aprovado a %.1f kbps! Pico de voz captado em %d%%.", snap.BitrateKbps, snap.PeakLevel)
			}
		} else if snap.PacketFlowOk {
			status = "silent_mic"
			switch i {
			case 0:
				line = fmt.Sprintf("Sua internet entregou %d pacotes UDP (%.1f%% perda), mas não escutei sua voz!", snap.PacketsReceived, snap.LossPct)
			case 1:
				line = "Conexão de rede estável, porém seu microfone ficou em silêncio ou muito baixo."
			default:
				line = "Verifique se você falou durante os 5 segundos ou escolha outro microfone nas configurações."
			}
		} else {
			status = "no_packets"
			switch i {
			case 0:
				line = "Não recebi pacotes de áudio do seu microfone via UDP."
			case 1:
				line = "Verifique se o microfone está liberado no Windows ou se o Firewall bloqueou UDP 50000-50100."
			default:
				line = "Falha na subida de mídia WebRTC."
			}
		}

		botReports = append(botReports, map[string]any{
			"botId":       b.ID,
			"displayName": b.DisplayName,
			"region":      b.Region,
			"avatarColor": b.AvatarColor,
			"status":      status,
			"message":     line,
		})
	}

	_ = target.SendSignal("nettest_result", map[string]any{
		"telemetry":  snap,
		"botReports": botReports,
	})
}

func streamPCMUNotes(
	ctx context.Context,
	track *webrtc.TrackLocalStaticRTP,
	seq *uint16,
	ts *uint32,
	ssrc uint32,
	notes []toneNote,
) {
	const sampleRate = 8000
	const frameSamples = 160 // 20ms @ 8000Hz

	pcm := make([]int16, 0, sampleRate*2)
	for _, n := range notes {
		toneSamples := (n.DurMs * sampleRate) / 1000
		attack := 64
		for i := 0; i < toneSamples; i++ {
			t := float64(i) / float64(sampleRate)
			env := 1.0
			if i < attack {
				env = float64(i) / float64(attack)
			} else if i > toneSamples-160 && toneSamples > 160 {
				env = float64(toneSamples-i) / 160.0
			}
			wave := math.Sin(2*math.Pi*n.FreqHz*t)*(1.0-n.Harmonic) +
				math.Sin(2*math.Pi*(n.FreqHz*2.0)*t)*n.Harmonic
			val := int(wave * env * n.Volume * 30000.0)
			if val > 32767 {
				val = 32767
			} else if val < -32768 {
				val = -32768
			}
			pcm = append(pcm, int16(val))
		}
		gapSamples := (n.GapMs * sampleRate) / 1000
		for g := 0; g < gapSamples; g++ {
			pcm = append(pcm, 0)
		}
	}

	ticker := time.NewTicker(20 * time.Millisecond)
	defer ticker.Stop()

	payload := make([]byte, frameSamples)
	for offset := 0; offset < len(pcm); offset += frameSamples {
		select {
		case <-ctx.Done():
			return
		case <-ticker.C:
		}

		for i := 0; i < frameSamples; i++ {
			idx := offset + i
			var s int16
			if idx < len(pcm) {
				s = pcm[idx]
			}
			payload[i] = linearToMuLaw(s)
		}

		*seq++
		*ts += frameSamples

		pkt := &rtp.Packet{
			Header: rtp.Header{
				Version:        2,
				PayloadType:    0, // G.711 PCMU
				SequenceNumber: *seq,
				Timestamp:      *ts,
				SSRC:           ssrc,
			},
			Payload: append([]byte(nil), payload...),
		}
		_ = track.WriteRTP(pkt)
	}
}

// ITU-T G.711 16-bit Linear PCM -> 8-bit μ-law encoder
func linearToMuLaw(sample int16) byte {
	const bias = 0x84
	const clip = 32635

	s := int(sample)
	sign := byte(0)
	if s < 0 {
		sign = 0x80
		s = -s
	}
	if s > clip {
		s = clip
	}
	s += bias

	exponent := byte(7)
	for expMask := 0x4000; (s&expMask) == 0 && exponent > 0; exponent-- {
		expMask >>= 1
	}
	mantissa := byte((s >> (exponent + 3)) & 0x0F)
	return ^(sign | (exponent << 4) | mantissa)
}
