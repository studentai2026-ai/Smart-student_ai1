export default function handler(req, res) {
  // السماح بالطلبات من التطبيق
  res.setHeader('Access-Control-Allow-Origin', '*');
  res.setHeader('Access-Control-Allow-Methods', 'POST, OPTIONS');
  res.setHeader('Access-Control-Allow-Headers', 'Content-Type');

  if (req.method === 'OPTIONS') {
    return res.status(200).end();
  }

  if (req.method !== 'POST') {
    return res.status(405).json({ valid: false, message: 'Method Not Allowed' });
  }

  try {
    const body = typeof req.body === 'string' ? JSON.parse(req.body) : (req.body || {});
    const enteredCode = String(body.code || '').trim().toUpperCase();

    if (!enteredCode) {
      return res.status(400).json({ valid: false, message: 'يرجى إدخال كود التفعيل' });
    }

    // قراءة الأكواد من إعدادات Vercel (Environment Variables)
    // مثال للقيمة: SUDAN-2026,PRO-101,SMART-VIP
    const rawCodes = process.env.PRO_ACTIVATION_CODES || 'STUDY-PRO-2026';
    const validCodes = rawCodes
      .split(',')
      .map((c) => c.trim().toUpperCase())
      .filter(Boolean);

    if (validCodes.includes(enteredCode)) {
      return res.status(200).json({
        valid: true,
        plan: 'pro',
        message: 'تم تفعيل الباقة المميزة بنجاح ⭐',
      });
    }

    return res.status(401).json({
      valid: false,
      message: 'كود التفعيل غير صحيح أو منتهي الصلاحية',
    });
  } catch (error) {
    return res.status(500).json({
      valid: false,
      message: 'حدث خطأ في السيرفر أثناء التحقق',
    });
  }
}
