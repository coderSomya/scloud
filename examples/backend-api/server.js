const express = require('express');
const cors = require('cors');
const helmet = require('helmet');
const morgan = require('morgan');

const app = express();
const PORT = process.env.PORT || 3000;

// Middleware
app.use(helmet());
app.use(cors());
app.use(morgan('combined'));
app.use(express.json());

// In-memory storage (in production, use a database)
let users = [
  { id: 1, name: 'John Doe', email: 'john@example.com', role: 'admin' },
  { id: 2, name: 'Jane Smith', email: 'jane@example.com', role: 'user' },
  { id: 3, name: 'Bob Johnson', email: 'bob@example.com', role: 'user' }
];

let posts = [
  { id: 1, title: 'First Post', content: 'This is the first post', authorId: 1, createdAt: new Date() },
  { id: 2, title: 'Second Post', content: 'This is the second post', authorId: 2, createdAt: new Date() }
];

// Health check endpoint
app.get('/health', (req, res) => {
  res.status(200).json({
    status: 'healthy',
    timestamp: new Date().toISOString(),
    uptime: process.uptime(),
    environment: process.env.NODE_ENV || 'development'
  });
});

// API Routes

// 1. Users API
app.get('/api/users', (req, res) => {
  res.json({
    success: true,
    data: users,
    count: users.length
  });
});

app.get('/api/users/:id', (req, res) => {
  const user = users.find(u => u.id === parseInt(req.params.id));
  if (!user) {
    return res.status(404).json({
      success: false,
      message: 'User not found'
    });
  }
  res.json({
    success: true,
    data: user
  });
});

app.post('/api/users', (req, res) => {
  const { name, email, role = 'user' } = req.body;
  
  if (!name || !email) {
    return res.status(400).json({
      success: false,
      message: 'Name and email are required'
    });
  }

  const newUser = {
    id: users.length + 1,
    name,
    email,
    role,
    createdAt: new Date()
  };

  users.push(newUser);
  
  res.status(201).json({
    success: true,
    data: newUser,
    message: 'User created successfully'
  });
});

// 2. Posts API
app.get('/api/posts', (req, res) => {
  res.json({
    success: true,
    data: posts,
    count: posts.length
  });
});

app.get('/api/posts/:id', (req, res) => {
  const post = posts.find(p => p.id === parseInt(req.params.id));
  if (!post) {
    return res.status(404).json({
      success: false,
      message: 'Post not found'
    });
  }
  res.json({
    success: true,
    data: post
  });
});

app.post('/api/posts', (req, res) => {
  const { title, content, authorId } = req.body;
  
  if (!title || !content || !authorId) {
    return res.status(400).json({
      success: false,
      message: 'Title, content, and authorId are required'
    });
  }

  const author = users.find(u => u.id === parseInt(authorId));
  if (!author) {
    return res.status(400).json({
      success: false,
      message: 'Author not found'
    });
  }

  const newPost = {
    id: posts.length + 1,
    title,
    content,
    authorId: parseInt(authorId),
    createdAt: new Date()
  };

  posts.push(newPost);
  
  res.status(201).json({
    success: true,
    data: newPost,
    message: 'Post created successfully'
  });
});

// 3. Analytics API
app.get('/api/analytics', (req, res) => {
  const userCount = users.length;
  const postCount = posts.length;
  const adminCount = users.filter(u => u.role === 'admin').length;
  const userCount_regular = users.filter(u => u.role === 'user').length;

  res.json({
    success: true,
    data: {
      users: {
        total: userCount,
        admins: adminCount,
        regular: userCount_regular
      },
      posts: {
        total: postCount
      },
      system: {
        uptime: process.uptime(),
        memory: process.memoryUsage(),
        environment: process.env.NODE_ENV || 'development'
      }
    }
  });
});

// 4. System Info API
app.get('/api/system', (req, res) => {
  res.json({
    success: true,
    data: {
      nodeVersion: process.version,
      platform: process.platform,
      arch: process.arch,
      memory: process.memoryUsage(),
      uptime: process.uptime(),
      environment: process.env.NODE_ENV || 'development',
      timestamp: new Date().toISOString()
    }
  });
});

// Root endpoint
app.get('/', (req, res) => {
  res.json({
    success: true,
    message: 'Backend API Server for Sovereign Cloud',
    version: '1.0.0',
    endpoints: {
      health: '/health',
      users: '/api/users',
      posts: '/api/posts',
      analytics: '/api/analytics',
      system: '/api/system'
    },
    timestamp: new Date().toISOString()
  });
});

// Error handling middleware
app.use((err, req, res, next) => {
  console.error(err.stack);
  res.status(500).json({
    success: false,
    message: 'Something went wrong!',
    error: process.env.NODE_ENV === 'development' ? err.message : 'Internal server error'
  });
});

// 404 handler
app.use((req, res) => {
  res.status(404).json({
    success: false,
    message: 'Endpoint not found'
  });
});

// Start server
app.listen(PORT, () => {
  console.log(`🚀 Backend API Server running on port ${PORT}`);
  console.log(`📊 Health check: http://localhost:${PORT}/health`);
  console.log(`📚 API Documentation: http://localhost:${PORT}/`);
}); 