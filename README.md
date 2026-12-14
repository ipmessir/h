# هم‌دان

پلتفرم رایگان آموزش آنلاین فارسی.

## فایل‌ها
- `index.html` کل رابط کاربری
- `schema.sql` پایگاه داده و سطح دسترسی (Supabase)
- `worker.js` و `wrangler.toml` رابط سرور (Cloudflare Worker)

## راه‌اندازی
1. در Supabase پروژه بسازید و `schema.sql` را در SQL Editor اجرا کنید.
2. در `index.html` مقدار `SUPABASE_URL` و `SUPABASE_KEY` (کلید anon) را بنویسید.
3. در Supabase > Authentication > URL Configuration آدرس GitHub Pages را وارد کنید.
4. در GitHub > Settings > Pages شاخه `main` را فعال کنید.
5. Worker را در Cloudflare منتشر کنید (`wrangler deploy`).

کلید `service_role` هرگز نباید در مخزن قرار بگیرد.
