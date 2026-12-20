// 只需要改这个文件。
// SUPABASE_URL：项目网址，只要 https://xxxx.supabase.co 这一段（后面的 /rest/v1/ 不要也行）。
// SUPABASE_ANON_KEY：填 Publishable key（以 sb_publishable_ 开头），在 Project Settings → API Keys 里复制。
//   它本来就是给网页公开用的，放到 GitHub 上没问题；真正的权限由 setup.sql 里的规则控制。
//   千万不要填 Secret key（以 sb_secret_ 开头）。
window.GALLERY_CONFIG = {
  SUPABASE_URL: "https://fgykpwbmjbezhhboflko.supabase.co",
  SUPABASE_ANON_KEY: "sb_publishable_KB5laZi6aEKljqYyNCjerQ_wDJxHxd_",

  // 网站名字，显示在左上角和浏览器标签上
  SITE_NAME: "王家相册"

  // 家庭口令不再写在这里：它保存在 Supabase 里（见 setup.sql 第 1 步），网页代码里看不到。
};
