package sfu

import (
	"testing"

	"github.com/pion/rtp"
	"github.com/voxguild/voice-go/internal/auth"
)

func TestPeerPTTMuteAndVideoMeta(t *testing.T) {
	p := &Peer{
		Claims: &auth.VoiceClaims{UserID: "u1"},
	}

	if !p.CanTransmitAudio() {
		t.Fatal("expected unmuted open-mic peer to transmit")
	}

	muted := true
	p.UpdateState(&muted, nil, nil, nil, nil, nil, nil, nil)
	if p.CanTransmitAudio() {
		t.Fatal("expected muted peer not to transmit")
	}

	muted = false
	ptt := true
	speaking := false
	p.UpdateState(&muted, nil, &speaking, &ptt, nil, nil, nil, nil)
	if p.CanTransmitAudio() {
		t.Fatal("expected PTT peer not to transmit when not speaking")
	}

	speaking = true
	p.UpdateState(nil, nil, &speaking, nil, nil, nil, nil, nil)
	if !p.CanTransmitAudio() {
		t.Fatal("expected PTT peer to transmit when holding PTT")
	}

	p.RegisterVideoMeta("s-1", "t-1", "screen")
	if got := p.ResolveVideoSource("s-1", "t-1"); got != "screen" {
		t.Fatalf("expected screen source, got %s", got)
	}
	if got := p.ResolveVideoSource("unknown", "unknown"); got != "cam" {
		t.Fatalf("expected default cam source, got %s", got)
	}
}

func TestAudioTelemetryAndMuLaw(t *testing.T) {
	var tel AudioTelemetry
	tel.Reset()

	payload := make([]byte, 90) // Active Opus voice frame size
	for seq := uint16(100); seq < 135; seq++ {
		// Simulate 1 dropped packet at seq 115
		if seq == 115 {
			continue
		}
		pkt := &rtp.Packet{
			Header: rtp.Header{
				Version:        2,
				PayloadType:    111,
				SequenceNumber: seq,
				Timestamp:      uint32(seq) * 960,
				SSRC:           0x1234,
			},
			Payload: payload,
		}
		raw, err := pkt.Marshal()
		if err != nil {
			t.Fatalf("marshal error: %v", err)
		}
		tel.RecordRTPPacket(raw)
	}
	tel.RecordClientLevel(42, true)

	snap := tel.Snapshot()
	if snap.PacketsReceived != 34 {
		t.Fatalf("expected 34 packets received, got %d", snap.PacketsReceived)
	}
	if snap.PacketsLost != 1 {
		t.Fatalf("expected 1 lost packet, got %d", snap.PacketsLost)
	}
	if !snap.HeardClearly || !snap.PacketFlowOk {
		t.Fatalf("expected HeardClearly=true, got %+v", snap)
	}

	// Silence (0) in mu-law should encode to 0xFF
	if b := linearToMuLaw(0); b != 0xFF {
		t.Fatalf("expected mu-law(0)=0xFF, got 0x%X", b)
	}
}
