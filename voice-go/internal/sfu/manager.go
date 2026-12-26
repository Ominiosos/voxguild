package sfu

import (
	"bytes"
	"encoding/json"
	"errors"
	"io"
	"log"
	"net/http"
	"strings"
	"sync"
	"time"

	"github.com/pion/rtcp"
	"github.com/pion/webrtc/v4"
	"github.com/voxguild/voice-go/internal/auth"
)

type ParticipantSnapshot struct {
	UserID        string `json:"userId"`
	DisplayName   string `json:"displayName"`
	AvatarColor   string `json:"avatarColor"`
	PhotoURL      string `json:"photoUrl,omitempty"`
	AvatarFrame   string `json:"avatarFrame,omitempty"`
	RoleColor     string `json:"roleColor,omitempty"`
	Muted         bool   `json:"muted"`
	Deafened      bool   `json:"deafened"`
	Speaking      bool   `json:"speaking"`
	PTTMode       bool   `json:"pttMode"`
	CameraOn      bool   `json:"cameraOn"`
	ScreenSharing bool   `json:"screenSharing"`
	AudioLevel    int    `json:"audioLevel"`
}

type SignalSender func(eventType string, payload any) error

type Peer struct {
	Claims     *auth.VoiceClaims
	PC         *webrtc.PeerConnection
	SendSignal SignalSender
	Telemetry  AudioTelemetry

	mu               sync.RWMutex
	sigMu            sync.Mutex
	muted            bool
	deafened         bool
	speaking         bool
	pttMode          bool
	loopback         bool
	cameraOn         bool
	screenSharing    bool
	audioLevel       int
	closed           bool
	negotiatePending bool
	initialOfferDone bool
	// Maps client streamId or trackId -> "cam" | "screen"
	videoMeta map[string]string
	// Maps trackKey ("<ownerUserId>:<source>") -> attached RTPSender on this peer's PC
	outbound map[string]*webrtc.RTPSender
}

func (p *Peer) Snapshot() ParticipantSnapshot {
	p.mu.RLock()
	defer p.mu.RUnlock()
	return ParticipantSnapshot{
		UserID:        p.Claims.UserID,
		DisplayName:   p.Claims.DisplayName,
		AvatarColor:   p.Claims.AvatarColor,
		PhotoURL:      p.Claims.PhotoURL,
		AvatarFrame:   p.Claims.AvatarFrame,
		RoleColor:     p.Claims.RoleColor,
		Muted:         p.muted,
		Deafened:      p.deafened,
		Speaking:      p.speaking,
		PTTMode:       p.pttMode,
		CameraOn:      p.cameraOn,
		ScreenSharing: p.screenSharing,
		AudioLevel:    p.audioLevel,
	}
}

func (p *Peer) UpdateState(muted, deafened, speaking, pttMode, loopback, cameraOn, screenSharing *bool, audioLevel *int) {
	p.mu.Lock()
	defer p.mu.Unlock()
	if muted != nil {
		p.muted = *muted
	}
	if deafened != nil {
		p.deafened = *deafened
	}
	if speaking != nil {
		p.speaking = *speaking
	}
	if pttMode != nil {
		p.pttMode = *pttMode
	}
	if loopback != nil {
		p.loopback = *loopback
	}
	if cameraOn != nil {
		p.cameraOn = *cameraOn
	}
	if screenSharing != nil {
		p.screenSharing = *screenSharing
	}
	if audioLevel != nil {
		p.audioLevel = *audioLevel
	}
	p.Telemetry.RecordClientLevel(p.audioLevel, p.speaking && !p.muted && !p.deafened)
}

func (p *Peer) RegisterVideoMeta(streamID, trackID, source string) {
	p.mu.Lock()
	defer p.mu.Unlock()
	if p.videoMeta == nil {
		p.videoMeta = make(map[string]string)
	}
	norm := "cam"
	if strings.EqualFold(source, "screen") {
		norm = "screen"
	}
	if streamID != "" {
		p.videoMeta[streamID] = norm
	}
	if trackID != "" {
		p.videoMeta[trackID] = norm
	}
}

func (p *Peer) ResolveVideoSource(streamID, trackID string) string {
	p.mu.RLock()
	defer p.mu.RUnlock()
	if p.videoMeta != nil {
		if src, ok := p.videoMeta[trackID]; ok {
			return src
		}
		if src, ok := p.videoMeta[streamID]; ok {
			return src
		}
	}
	lowerStream := strings.ToLower(streamID)
	lowerTrack := strings.ToLower(trackID)
	if strings.Contains(lowerStream, "screen") || strings.Contains(lowerTrack, "screen") {
		return "screen"
	}
	if p.screenSharing && !p.cameraOn {
		return "screen"
	}
	return "cam"
}

func (p *Peer) IsLoopback() bool {
	p.mu.RLock()
	defer p.mu.RUnlock()
	return p.loopback
}

func (p *Peer) CanTransmitAudio() bool {
	p.mu.RLock()
	defer p.mu.RUnlock()
	if p.muted || p.deafened {
		return false
	}
	if p.pttMode && !p.speaking {
		return false
	}
	return true
}

func (p *Peer) RequestKeyframe(ssrc webrtc.SSRC) {
	p.mu.RLock()
	closed := p.closed
	pc := p.PC
	p.mu.RUnlock()
	if closed || pc == nil || ssrc == 0 {
		return
	}
	_ = pc.WriteRTCP([]rtcp.Packet{
		&rtcp.PictureLossIndication{MediaSSRC: uint32(ssrc)},
	})
}

func (p *Peer) NegotiateFromServer() {
	p.sigMu.Lock()
	defer p.sigMu.Unlock()

	p.mu.RLock()
	closed := p.closed
	initDone := p.initialOfferDone
	p.mu.RUnlock()

	if closed || p.PC == nil || !initDone {
		p.negotiatePending = true
		return
	}

	if p.PC.SignalingState() != webrtc.SignalingStateStable {
		p.negotiatePending = true
		return
	}

	offer, err := p.PC.CreateOffer(nil)
	if err != nil {
		log.Printf("[sfu] server CreateOffer error for %s: %v", p.Claims.UserID, err)
		return
	}
	if err := p.PC.SetLocalDescription(offer); err != nil {
		log.Printf("[sfu] server SetLocalDescription error for %s: %v", p.Claims.UserID, err)
		return
	}
	p.negotiatePending = false
	_ = p.SendSignal("sfu_offer", offer)
}

func (p *Peer) HandleClientOffer(offer webrtc.SessionDescription) error {
	p.sigMu.Lock()
	defer p.sigMu.Unlock()

	if err := p.PC.SetRemoteDescription(offer); err != nil {
		return err
	}
	answer, err := p.PC.CreateAnswer(nil)
	if err != nil {
		return err
	}
	if err := p.PC.SetLocalDescription(answer); err != nil {
		return err
	}

	p.mu.Lock()
	p.initialOfferDone = true
	p.mu.Unlock()

	if err := p.SendSignal("answer", answer); err != nil {
		return err
	}

	if p.negotiatePending {
		go func() {
			time.Sleep(60 * time.Millisecond)
			p.NegotiateFromServer()
		}()
	}
	return nil
}

func (p *Peer) HandleClientAnswer(answer webrtc.SessionDescription) error {
	p.sigMu.Lock()
	pending := false
	err := p.PC.SetRemoteDescription(answer)
	if err == nil && p.negotiatePending {
		pending = true
		p.negotiatePending = false
	}
	p.sigMu.Unlock()

	if pending {
		go func() {
			time.Sleep(40 * time.Millisecond)
			p.NegotiateFromServer()
		}()
	}
	return err
}

func (p *Peer) Close() {
	p.mu.Lock()
	if p.closed {
		p.mu.Unlock()
		return
	}
	p.closed = true
	p.mu.Unlock()

	if p.PC != nil {
		_ = p.PC.Close()
	}
}

type forwardedTrack struct {
	key         string // "<ownerUserID>:audio" | "<ownerUserID>:cam" | "<ownerUserID>:screen"
	ownerUserID string
	source      string // "audio" | "cam" | "screen"
	isVideo     bool
	ssrc        webrtc.SSRC
	publisher   *Peer
	track       *webrtc.TrackLocalStaticRTP
}

type Room struct {
	ChannelID string
	ServerID  string

	mu     sync.RWMutex
	peers  map[string]*Peer
	tracks map[string]*forwardedTrack
	onEvt  func(event string, room *Room, payload map[string]any)
}

func NewRoom(channelID, serverID string, onEvt func(string, *Room, map[string]any)) *Room {
	return &Room{
		ChannelID: channelID,
		ServerID:  serverID,
		peers:     make(map[string]*Peer),
		tracks:    make(map[string]*forwardedTrack),
		onEvt:     onEvt,
	}
}

func (r *Room) AddPeer(peer *Peer) {
	r.mu.Lock()
	if old, exists := r.peers[peer.Claims.UserID]; exists {
		old.Close()
	}
	peer.outbound = make(map[string]*webrtc.RTPSender)
	if peer.videoMeta == nil {
		peer.videoMeta = make(map[string]string)
	}
	r.peers[peer.Claims.UserID] = peer

	addedExisting := false
	videoPublishersToPLI := make([]*forwardedTrack, 0)
	for key, ft := range r.tracks {
		if ft.ownerUserID == peer.Claims.UserID {
			continue
		}
		if sender, err := peer.PC.AddTrack(ft.track); err == nil {
			peer.outbound[key] = sender
			addedExisting = true
			go r.drainRTCP(sender, ft)
			if ft.isVideo {
				videoPublishersToPLI = append(videoPublishersToPLI, ft)
			}
		}
	}
	if addedExisting {
		peer.negotiatePending = true
	}
	r.mu.Unlock()

	for _, ft := range videoPublishersToPLI {
		go func(f *forwardedTrack) {
			time.Sleep(250 * time.Millisecond)
			f.publisher.RequestKeyframe(f.ssrc)
		}(ft)
	}

	r.BroadcastSignal(peer.Claims.UserID, "peer_joined", peer.Snapshot())
	r.emitEvent("peer_joined", map[string]any{
		"userId":       peer.Claims.UserID,
		"participants": r.Snapshots(),
	})
}

// RelayP2PSignal forwards direct P2P WebRTC SDP/ICE signaling strictly between
// two authenticated peers currently inside the same voice room.
func (r *Room) RelayP2PSignal(fromUserID, targetUserID, sigType string, data json.RawMessage) bool {
	if fromUserID == "" || targetUserID == "" || fromUserID == targetUserID {
		return false
	}
	r.mu.RLock()
	_, senderInRoom := r.peers[fromUserID]
	targetPeer, targetInRoom := r.peers[targetUserID]
	r.mu.RUnlock()

	if !senderInRoom || !targetInRoom || targetPeer == nil {
		return false
	}
	_ = targetPeer.SendSignal("p2p_signal", map[string]any{
		"fromUserId": fromUserID,
		"sigType":    sigType,
		"data":       data,
	})
	return true
}

func (r *Room) RemovePeer(userID string) int {
	r.mu.Lock()
	peer, exists := r.peers[userID]
	if !exists {
		count := len(r.peers)
		r.mu.Unlock()
		return count
	}
	delete(r.peers, userID)

	removedKeys := make([]string, 0, 3)
	for key, ft := range r.tracks {
		if ft.ownerUserID == userID {
			delete(r.tracks, key)
			removedKeys = append(removedKeys, key)
		}
	}

	affected := make([]*Peer, 0, len(r.peers))
	for _, p := range r.peers {
		peerChanged := false
		for _, key := range removedKeys {
			if sender, ok := p.outbound[key]; ok {
				_ = p.PC.RemoveTrack(sender)
				delete(p.outbound, key)
				peerChanged = true
			}
		}
		if peerChanged {
			affected = append(affected, p)
		}
	}
	count := len(r.peers)
	r.mu.Unlock()

	peer.Close()
	for _, p := range affected {
		_ = p.SendSignal("peer_left", map[string]any{"userId": userID})
		p.NegotiateFromServer()
	}

	r.emitEvent("peer_left", map[string]any{
		"userId":       userID,
		"participants": r.Snapshots(),
	})
	return count
}

// ForwardMediaTrack fans out incoming Audio, Camera Video, or Screen Share Video RTP packets
// to all subscribed peers in the room.
func (r *Room) ForwardMediaTrack(publisher *Peer, remote *webrtc.TrackRemote) {
	isVideo := remote.Kind() == webrtc.RTPCodecTypeVideo
	source := "audio"
	if isVideo {
		source = publisher.ResolveVideoSource(remote.StreamID(), remote.ID())
	}

	uid := publisher.Claims.UserID
	trackKey := uid + ":" + source
	// Naming streamID as "<source>:<userId>" (e.g. "cam:u123", "screen:u123", "audio:u123")
	// allows Flutter subscribers to immediately bind video streams to the right user & tile!
	outStreamID := source + ":" + uid
	outTrackID := source + "-" + uid

	codecCap := remote.Codec().RTPCodecCapability
	localTrack, err := webrtc.NewTrackLocalStaticRTP(codecCap, outTrackID, outStreamID)
	if err != nil {
		log.Printf("[sfu] failed creating local %s track for %s: %v", source, uid, err)
		return
	}

	ft := &forwardedTrack{
		key:         trackKey,
		ownerUserID: uid,
		source:      source,
		isVideo:     isVideo,
		ssrc:        remote.SSRC(),
		publisher:   publisher,
		track:       localTrack,
	}

	r.mu.Lock()
	// If replacing an old track of the same key, detach previous senders first
	if _, existed := r.tracks[trackKey]; existed {
		for _, p := range r.peers {
			if oldSender, ok := p.outbound[trackKey]; ok {
				_ = p.PC.RemoveTrack(oldSender)
				delete(p.outbound, trackKey)
			}
		}
	}
	r.tracks[trackKey] = ft

	subscribers := make([]*Peer, 0, len(r.peers))
	for peerUID, p := range r.peers {
		if peerUID == uid {
			// Only loop back audio when audio loopback test is enabled; never echo own video
			if isVideo || !publisher.IsLoopback() {
				continue
			}
		}
		if sender, err := p.PC.AddTrack(localTrack); err == nil {
			p.outbound[trackKey] = sender
			subscribers = append(subscribers, p)
			go r.drainRTCP(sender, ft)
		}
	}
	r.mu.Unlock()

	for _, sub := range subscribers {
		sub.NegotiateFromServer()
	}

	// Periodic PLI keyframe refresh for video tracks so newly joined or recovering
	// decoders always get crisp keyframes
	stopPLI := make(chan struct{})
	if isVideo {
		go func() {
			publisher.RequestKeyframe(remote.SSRC())
			ticker := time.NewTicker(3 * time.Second)
			defer ticker.Stop()
			for {
				select {
				case <-stopPLI:
					return
				case <-ticker.C:
					publisher.RequestKeyframe(remote.SSRC())
				}
			}
		}()
	}

	defer func() {
		close(stopPLI)
		r.removeSingleTrack(trackKey, ft)
	}()

	buf := make([]byte, 4096)
	for {
		n, _, readErr := remote.Read(buf)
		if readErr != nil {
			if !errors.Is(readErr, io.EOF) {
				log.Printf("[sfu] %s track ended for %s: %v", source, uid, readErr)
			}
			return
		}
		if !isVideo {
			publisher.Telemetry.RecordRTPPacket(buf[:n])
		}
		if !isVideo && !publisher.CanTransmitAudio() {
			continue
		}
		if _, writeErr := localTrack.Write(buf[:n]); writeErr != nil && !errors.Is(writeErr, io.ErrClosedPipe) {
			log.Printf("[sfu] %s fanout write error: %v", source, writeErr)
			return
		}
	}
}

func (r *Room) removeSingleTrack(trackKey string, expected *forwardedTrack) {
	r.mu.Lock()
	cur, ok := r.tracks[trackKey]
	if !ok || cur != expected {
		r.mu.Unlock()
		return
	}
	delete(r.tracks, trackKey)

	affected := make([]*Peer, 0, len(r.peers))
	for _, p := range r.peers {
		if sender, attached := p.outbound[trackKey]; attached {
			_ = p.PC.RemoveTrack(sender)
			delete(p.outbound, trackKey)
			affected = append(affected, p)
		}
	}
	r.mu.Unlock()

	for _, p := range affected {
		_ = p.SendSignal("track_ended", map[string]any{
			"userId": expected.ownerUserID,
			"source": expected.source,
		})
		p.NegotiateFromServer()
	}
}

func (r *Room) RemovePeerVideoSource(peer *Peer, source string) {
	trackKey := peer.Claims.UserID + ":" + source
	r.mu.RLock()
	ft := r.tracks[trackKey]
	r.mu.RUnlock()
	if ft != nil {
		r.removeSingleTrack(trackKey, ft)
	}
}

func (r *Room) SetPeerLoopback(peer *Peer, enabled bool) {
	uid := peer.Claims.UserID
	audioKey := uid + ":audio"
	r.mu.Lock()
	ft, hasTrack := r.tracks[audioKey]
	_, alreadyAttached := peer.outbound[audioKey]
	changed := false
	if enabled && hasTrack && !alreadyAttached {
		if sender, err := peer.PC.AddTrack(ft.track); err == nil {
			peer.outbound[audioKey] = sender
			changed = true
			go r.drainRTCP(sender, ft)
		}
	} else if !enabled && alreadyAttached {
		if sender, ok := peer.outbound[audioKey]; ok {
			_ = peer.PC.RemoveTrack(sender)
			delete(peer.outbound, audioKey)
			changed = true
		}
	}
	r.mu.Unlock()

	if changed {
		peer.NegotiateFromServer()
	}
}

// drainRTCP reads incoming RTCP packets on an RTPSender and forwards PLI/FIR
// requests back to the video publisher so keyframes are emitted immediately on packet loss.
func (r *Room) drainRTCP(sender *webrtc.RTPSender, ft *forwardedTrack) {
	for {
		pkts, _, err := sender.ReadRTCP()
		if err != nil {
			return
		}
		if ft != nil && ft.isVideo {
			for _, pkt := range pkts {
				switch pkt.(type) {
				case *rtcp.PictureLossIndication, *rtcp.FullIntraRequest:
					ft.publisher.RequestKeyframe(ft.ssrc)
				}
			}
		}
	}
}

func (r *Room) BroadcastSignal(exceptUserID, eventType string, payload any) {
	r.mu.RLock()
	targets := make([]*Peer, 0, len(r.peers))
	for uid, p := range r.peers {
		if uid != exceptUserID {
			targets = append(targets, p)
		}
	}
	r.mu.RUnlock()

	for _, p := range targets {
		_ = p.SendSignal(eventType, payload)
	}
}

func (r *Room) Snapshots() []ParticipantSnapshot {
	r.mu.RLock()
	defer r.mu.RUnlock()
	out := make([]ParticipantSnapshot, 0, len(r.peers))
	for _, p := range r.peers {
		out = append(out, p.Snapshot())
	}
	return out
}

func (r *Room) emitEvent(event string, payload map[string]any) {
	if r.onEvt != nil {
		r.onEvt(event, r, payload)
	}
}

type Manager struct {
	mu             sync.RWMutex
	rooms          map[string]*Room
	webhookURL     string
	internalSecret string
	httpClient     *http.Client
}

func NewManager(webhookURL, internalSecret string) *Manager {
	return &Manager{
		rooms:          make(map[string]*Room),
		webhookURL:     webhookURL,
		internalSecret: internalSecret,
		httpClient:     &http.Client{Timeout: 3 * time.Second},
	}
}

func (m *Manager) GetOrCreateRoom(channelID, serverID string) *Room {
	m.mu.Lock()
	defer m.mu.Unlock()
	if room, ok := m.rooms[channelID]; ok {
		return room
	}
	room := NewRoom(channelID, serverID, m.postWebhook)
	m.rooms[channelID] = room
	return room
}

func (m *Manager) RemovePeer(channelID, userID string) {
	m.mu.Lock()
	room, ok := m.rooms[channelID]
	m.mu.Unlock()
	if !ok {
		return
	}
	if remaining := room.RemovePeer(userID); remaining == 0 {
		m.mu.Lock()
		delete(m.rooms, channelID)
		m.mu.Unlock()
	}
}

// EvictUserFromServer immediately disconnects a kicked/revoked user from all voice rooms in a server.
func (m *Manager) EvictUserFromServer(serverID, userID string) int {
	m.mu.RLock()
	targets := make([]*Room, 0)
	for _, r := range m.rooms {
		if serverID == "" || r.ServerID == serverID {
			targets = append(targets, r)
		}
	}
	m.mu.RUnlock()

	evicted := 0
	for _, r := range targets {
		_ = r.SendEvictionNotice(userID)
		remaining := r.RemovePeer(userID)
		evicted++
		if remaining == 0 {
			m.mu.Lock()
			delete(m.rooms, r.ChannelID)
			m.mu.Unlock()
		}
	}
	return evicted
}

func (r *Room) SendEvictionNotice(userID string) error {
	r.mu.RLock()
	p, ok := r.peers[userID]
	r.mu.RUnlock()
	if !ok {
		return nil
	}
	return p.SendSignal("evicted", map[string]any{"reason": "removed_from_server"})
}

type RoomSummary struct {
	ChannelID    string                `json:"channelId"`
	ServerID     string                `json:"serverId"`
	Participants []ParticipantSnapshot `json:"participants"`
}

func (m *Manager) ListRooms() []RoomSummary {
	m.mu.RLock()
	defer m.mu.RUnlock()
	out := make([]RoomSummary, 0, len(m.rooms))
	for _, r := range m.rooms {
		out = append(out, RoomSummary{
			ChannelID:    r.ChannelID,
			ServerID:     r.ServerID,
			Participants: r.Snapshots(),
		})
	}
	return out
}

func (m *Manager) postWebhook(event string, room *Room, extra map[string]any) {
	if m.webhookURL == "" || room.ServerID == "nettest" {
		return
	}
	body := map[string]any{
		"event":      event,
		"channel_id": room.ChannelID,
		"server_id":  room.ServerID,
	}
	for k, v := range extra {
		body[k] = v
	}
	raw, err := json.Marshal(body)
	if err != nil {
		return
	}
	go func() {
		req, err := http.NewRequest(http.MethodPost, m.webhookURL, bytes.NewReader(raw))
		if err != nil {
			return
		}
		req.Header.Set("Content-Type", "application/json")
		req.Header.Set("X-Vox-Internal-Secret", m.internalSecret)
		resp, err := m.httpClient.Do(req)
		if err != nil {
			return
		}
		_ = resp.Body.Close()
	}()
}
