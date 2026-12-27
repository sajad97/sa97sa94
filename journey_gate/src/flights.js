// Live flight offers from Duffel (https://duffel.com), priced in IQD.

const DUFFEL_API = (env) => env.DUFFEL_API || 'https://api.duffel.com';
/** The key set on the server, or the one typed into the admin panel. */
export const duffelKey = (env, settings) => env.DUFFEL_TOKEN || settings.keys?.duffel || '';

/** Asks Duffel whether a key works. Returns an error code, or '' when it does. */
export async function checkDuffel(env, key) {
  try {
    const r = await fetch(`${DUFFEL_API(env)}/air/airlines?limit=1`, {
      headers: { Authorization: `Bearer ${key}`, 'Duffel-Version': 'v2', Accept: 'application/json' },
      signal: AbortSignal.timeout(15000),
    });
    if (r.ok) return '';
    return r.status === 401 || r.status === 403 ? 'duffel refused the key' : 'duffel is not reachable';
  } catch { return 'duffel is not reachable'; }
}

const CABINS = ['economy', 'business', 'first'];

/** "PT3H10M" / "P1DT2H5M" → minutes. */
export function isoMinutes(s) {
  const m = /^P(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?)?$/.exec(String(s || ''));
  return m ? (+(m[1] || 0)) * 1440 + (+(m[2] || 0)) * 60 + (+(m[3] || 0)) : 0;
}

const minutesBetween = (a, b) => Math.round((Date.parse(b + 'Z') - Date.parse(a + 'Z')) / 60000);

/** Turns one Duffel offer with a single slice into the app's flight shape. */
export function mapOffer(o, settings, rules = {}) {
  const slice = o.slices?.[0];
  const segs = slice?.segments || [];
  if (!segs.length) return null;
  const rate = settings.fx?.[o.total_currency];
  if (!rate) return null;
  const first = segs[0], last = segs[segs.length - 1];
  const carrier = first.marketing_carrier || o.owner || {};
  const rule = rules[carrier.iata_code] || {};
  if (rule.hidden) return null;
  const markup = rule.markup ?? (Number(settings.markup) || 0);
  const layover = segs.slice(1).reduce((s, g, i) => s + minutesBetween(segs[i].arriving_at, g.departing_at), 0);
  const bags = (first.passengers?.[0]?.baggages || [])
    .filter((b) => b.type === 'checked').reduce((s, b) => s + (b.quantity || 0), 0);
  const iqd = Number(o.total_amount) * rate * (1 + markup / 100);
  return {
    offer: o.id,
    expires: o.expires_at || null,
    currency: o.total_currency,
    amount: o.total_amount,
    total: Math.ceil(iqd / 1000) * 1000,
    airline: { code: carrier.iata_code || '', name: carrier.name || '', logo: carrier.logo_symbol_url || '' },
    number: `${carrier.iata_code || ''}${first.marketing_carrier_flight_number || ''}`,
    from: first.origin?.iata_code,
    to: last.destination?.iata_code,
    dep: first.departing_at,
    arr: last.arriving_at,
    minutes: isoMinutes(slice.duration) || segs.reduce((s, g) => s + isoMinutes(g.duration), 0) + layover,
    via: segs.length > 1 ? segs[0].destination?.iata_code : null,
    stops: segs.length - 1,
    layover,
    bags,
    refundable: !!o.conditions?.refund_before_departure?.allowed,
  };
}

/**
 * Searches one-way offers for one leg. q holds from, to, date (YYYY-MM-DD),
 * adults, children, infants and cabin (0 economy, 1 business, 2 first).
 */
export async function searchFlights(env, settings, q, rules) {
  const passengers = [
    ...Array(q.adults).fill({ type: 'adult' }),
    ...Array(q.children).fill({ age: 8 }),
    ...Array(q.infants).fill({ type: 'infant_without_seat' }),
  ];
  const r = await fetch(`${DUFFEL_API(env)}/air/offer_requests?return_offers=true&supplier_timeout=15000`, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${duffelKey(env, settings)}`,
      'Duffel-Version': 'v2',
      'Content-Type': 'application/json',
      Accept: 'application/json',
    },
    body: JSON.stringify({
      data: {
        slices: [{ origin: q.from, destination: q.to, departure_date: q.date }],
        passengers,
        cabin_class: CABINS[q.cabin] || 'economy',
        max_connections: 1,
      },
    }),
  });
  if (!r.ok) throw new Error(`duffel ${r.status}: ${(await r.text()).slice(0, 300)}`);
  const offers = (await r.json()).data?.offers || [];
  return offers.map((o) => mapOffer(o, settings, rules)).filter(Boolean)
    .sort((a, b) => a.total - b.total).slice(0, 40);
}
