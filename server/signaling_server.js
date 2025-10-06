const WebSocket = require('ws');
const express = require('express');
const http = require('http');

const app = express();
const server = http.createServer(app);

// Create WebSocket server
const wss = new WebSocket.Server({ 
  server,
  perMessageDeflate: false 
});

const rooms = new Map();

wss.on('connection', (ws, req) => {
  console.log('New client connected from:', req.connection.remoteAddress);
  
  ws.on('message', (data) => {
    try {
      const message = JSON.parse(data.toString());
      handleMessage(ws, message);
    } catch (error) {
      console.error('Failed to parse message:', error);
      ws.send(JSON.stringify({
        type: 'error',
        message: 'Invalid message format'
      }));
    }
  });

  ws.on('close', () => {
    console.log('Client disconnected');
    removeFromAllRooms(ws);
  });

  ws.on('error', (error) => {
    console.error('WebSocket error:', error);
  });

  // Send welcome message
  ws.send(JSON.stringify({
    type: 'connected',
    message: 'Connected to signaling server'
  }));
});

function handleMessage(ws, message) {
  const { type, roomId } = message;
  
  console.log('Received message:', type, roomId ? `in room ${roomId}` : '');

  switch (type) {
    case 'create-room':
      createRoom(ws, message);
      break;
    
    case 'join-room':
      joinRoom(ws, message);
      break;
    
    case 'leave-room':
      leaveRoom(ws, message);
      break;
    
    case 'offer':
    case 'answer':
    case 'ice-candidate':
      relayMessage(ws, message);
      break;
    
    case 'join-request':
      handleJoinRequest(ws, message);
      break;
    
    default:
      console.log('Unknown message type:', type);
  }
}

function createRoom(ws, message) {
  const { roomId, hostInfo } = message;
  
  if (rooms.has(roomId)) {
    ws.send(JSON.stringify({
      type: 'error',
      message: 'Room already exists'
    }));
    return;
  }

  const room = {
    id: roomId,
    host: ws,
    hostInfo,
    participants: new Set(),
    createdAt: new Date()
  };

  rooms.set(roomId, room);
  ws.roomId = roomId;
  ws.isHost = true;

  ws.send(JSON.stringify({
    type: 'room-created',
    roomId,
    message: 'Room created successfully'
  }));

  console.log(`Room ${roomId} created`);
}

function joinRoom(ws, message) {
  const { roomId, participantInfo } = message;
  
  const room = rooms.get(roomId);
  if (!room) {
    ws.send(JSON.stringify({
      type: 'error',
      message: 'Room not found'
    }));
    return;
  }

  room.participants.add(ws);
  ws.roomId = roomId;
  ws.participantInfo = participantInfo;

  // Notify host
  room.host.send(JSON.stringify({
    type: 'participant-joined',
    participantInfo,
    participantCount: room.participants.size
  }));

  // Notify participant
  ws.send(JSON.stringify({
    type: 'room-joined',
    roomId,
    hostInfo: room.hostInfo,
    message: 'Joined room successfully'
  }));

  console.log(`Participant joined room ${roomId}. Total participants: ${room.participants.size}`);
}

function handleJoinRequest(ws, message) {
  const { participantName } = message;
  
  // For direct connection without room concept
  ws.participantName = participantName;
  
  // Broadcast to all other clients (host)
  wss.clients.forEach(client => {
    if (client !== ws && client.readyState === WebSocket.OPEN) {
      client.send(JSON.stringify({
        type: 'join-request',
        participantName,
        fromId: generateId()
      }));
    }
  });

  ws.send(JSON.stringify({
    type: 'join-response',
    success: true,
    message: 'Join request sent'
  }));
}

function leaveRoom(ws, message) {
  const roomId = ws.roomId;
  if (!roomId) return;

  const room = rooms.get(roomId);
  if (!room) return;

  if (ws.isHost) {
    // Host leaving - close room
    room.participants.forEach(participant => {
      participant.send(JSON.stringify({
        type: 'room-closed',
        message: 'Host has left the room'
      }));
      delete participant.roomId;
    });
    
    rooms.delete(roomId);
    console.log(`Room ${roomId} closed by host`);
  } else {
    // Participant leaving
    room.participants.delete(ws);
    
    room.host.send(JSON.stringify({
      type: 'participant-left',
      participantInfo: ws.participantInfo,
      participantCount: room.participants.size
    }));
    
    console.log(`Participant left room ${roomId}. Remaining: ${room.participants.size}`);
  }

  delete ws.roomId;
  delete ws.isHost;
}

function relayMessage(sender, message) {
  // Relay WebRTC signaling messages
  wss.clients.forEach(client => {
    if (client !== sender && client.readyState === WebSocket.OPEN) {
      client.send(JSON.stringify(message));
    }
  });
}

function removeFromAllRooms(ws) {
  if (ws.roomId) {
    leaveRoom(ws, { roomId: ws.roomId });
  }
}

function generateId() {
  return Math.random().toString(36).substr(2, 9);
}

// Health check endpoint
app.get('/health', (req, res) => {
  res.json({
    status: 'ok',
    rooms: rooms.size,
    connections: wss.clients.size,
    uptime: process.uptime()
  });
});

// Start server
const PORT = process.env.PORT || 8080;
server.listen(PORT, () => {
  console.log(`Screen Share Signaling Server running on port ${PORT}`);
  console.log(`Health check: http://localhost:${PORT}/health`);
});

// Cleanup on shutdown
process.on('SIGINT', () => {
  console.log('Shutting down server...');
  wss.close(() => {
    server.close(() => {
      console.log('Server shutdown complete');
      process.exit(0);
    });
  });
});