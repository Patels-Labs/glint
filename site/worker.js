// The site is static (public/). This Worker only answers the two routes no file matches, and both point at the newest
// release. They read the same appcast.xml that Sparkle reads (SUFeedURL in Resources/Info.plist), so the website and
// the app's own updates always agree, and publishing a release updates the site without redeploying it.
const REPO = 'Patels-Labs/glint'

export async function latest() {
  const res = await fetch(`https://github.com/${REPO}/releases/latest/download/appcast.xml`, { cf: { cacheTtl: 300, cacheEverything: true } })
  if (!res.ok) return null
  const item = (await res.text()).split('<item>')[1] ?? ''
  const tag = name => item.match(new RegExp(`<${name}>([^<]*)</${name}>`))?.[1]
  const enclosure = item.match(/<enclosure\b[^>]*>/)?.[0] ?? ''
  const url = enclosure.match(/\burl="([^"]+)"/)?.[1]
  if (!url) return null
  const release = url.match(/\/releases\/download\/([^/]+)\//)?.[1]
  return {
    version: tag('sparkle:shortVersionString'),
    minimumSystemVersion: tag('sparkle:minimumSystemVersion'),
    size: Number(enclosure.match(/\blength="(\d+)"/)?.[1]) || null,
    date: tag('pubDate'),
    url,
    notes: release ? `https://github.com/${REPO}/releases/tag/${release}` : `https://github.com/${REPO}/releases`,
  }
}

export default {
  async fetch(request, env) {
    const { pathname } = new URL(request.url)
    if (pathname === '/download') {
      // If GitHub can't be reached, the releases page still has every download.
      const l = await latest().catch(() => null)
      return Response.redirect(l?.url ?? `https://github.com/${REPO}/releases/latest`, 302)
    }
    if (pathname === '/latest.json') {
      const l = await latest().catch(() => null)
      return Response.json(l ?? { error: 'Release info is unavailable right now' }, { status: l ? 200 : 502, headers: { 'cache-control': 'public, max-age=300' } })
    }
    return env.ASSETS.fetch(request)
  },
}
