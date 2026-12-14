export default async function handler(req, res) {
  if (req.method !== 'POST') {
    return res.status(405).json({ error: 'Method not allowed. Use POST.' });
  }

  const apiKey = process.env.OPENROUTER_API_KEY;
  if (!apiKey) {
    return res.status(500).json({
      error: 'Server missing OPENROUTER_API_KEY environment variable.',
    });
  }

  try {
    const body = typeof req.body === 'string' ? JSON.parse(req.body) : req.body;
    const { model, messages, max_tokens } = body || {};

    if (!messages || !Array.isArray(messages)) {
      return res.status(400).json({ error: 'Invalid messages payload.' });
    }

    const fallbackModels = [
      model || 'openrouter/free',
      'openrouter/free',
      'google/gemma-3-27b-it:free',
      'meta-llama/llama-3.3-70b-instruct:free',
    ];
    const uniqueModels = [...new Set(fallbackModels)];

    let lastStatus = 500;
    let lastText = '';

    for (const candidateModel of uniqueModels) {
      const upstream = await fetch('https://openrouter.ai/api/v1/chat/completions', {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${apiKey}`,
          'Content-Type': 'application/json',
          'HTTP-Referer': 'https://github.com/studentai2026-ai/Smart-student_ai1',
          'X-Title': 'Study AI Assistant',
        },
        body: JSON.stringify({
          model: candidateModel,
          messages,
          ...(max_tokens ? { max_tokens } : {}),
        }),
      });

      lastStatus = upstream.status;
      lastText = await upstream.text();

      if (upstream.status === 200) {
        res.status(200);
        res.setHeader('Content-Type', 'application/json; charset=utf-8');
        return res.send(lastText);
      }

      if (![404, 429, 502, 503].includes(upstream.status)) {
        break;
      }
    }

    res.status(lastStatus);
    res.setHeader('Content-Type', 'application/json; charset=utf-8');
    return res.send(lastText);
  } catch (err) {
    return res.status(500).json({
      error: `Proxy error: ${err.message || 'Unknown error'}`,
    });
  }
}
