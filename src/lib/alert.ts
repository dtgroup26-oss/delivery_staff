import { Vibration } from 'react-native';
import { createAudioPlayer, setAudioModeAsync, type AudioPlayer, type AudioSource } from 'expo-audio';

/** Built-in offer tones (bundled with the app; the admin picks one). Names match the server's offer_tone. */
export const OFFER_TONES = {
  classic: require('../../assets/sounds/offer_alert.wav'),
  bell: require('../../assets/sounds/tone_bell.wav'),
  siren: require('../../assets/sounds/tone_siren.wav'),
  beep: require('../../assets/sounds/tone_beep.wav'),
  chime: require('../../assets/sounds/tone_chime.wav'),
} as const;
export type OfferTone = keyof typeof OFFER_TONES;

export interface ToneChoice {
  tone?: string | null;
  /** Full URL of a tone the admin uploaded; played instead of the built-in one when it loads. */
  url?: string | null;
}

/** Loud repeating ring + vibration while an offer is open. */
let player: AudioPlayer | null = null;
let playerKey = '';
let ringing = false;

function builtIn(tone?: string | null): AudioSource {
  return OFFER_TONES[(tone as OfferTone) in OFFER_TONES ? (tone as OfferTone) : 'classic'];
}

function load(key: string, source: AudioSource): AudioPlayer {
  if (player && playerKey === key) return player;
  try {
    player?.remove();
  } catch {
    // ignore
  }
  player = createAudioPlayer(source);
  playerKey = key;
  return player;
}

/** Waits until the player has the file (an uploaded tone comes over the network). */
async function loaded(p: AudioPlayer, ms: number): Promise<boolean> {
  const end = Date.now() + ms;
  while (Date.now() < end) {
    if (p.isLoaded) return true;
    await new Promise((r) => setTimeout(r, 100));
  }
  return p.isLoaded;
}

export async function startOfferAlert(choice: ToneChoice = {}) {
  if (ringing) return;
  ringing = true;
  Vibration.vibrate([0, 800, 500], true);
  try {
    await setAudioModeAsync({
      playsInSilentMode: true,
      shouldPlayInBackground: true,
      interruptionMode: 'doNotMix',
    });
    let p: AudioPlayer | null = null;
    if (choice.url) {
      p = load('url:' + choice.url, { uri: choice.url });
      // a broken or unreachable upload must never leave the rider without a ring
      if (!(await loaded(p, 4000))) p = null;
    }
    if (!p) p = load('tone:' + (choice.tone || 'classic'), builtIn(choice.tone));
    p.loop = true;
    p.volume = 1;
    await p.seekTo(0);
    if (ringing) {
      p.play();
      // Android shows a media card while the ring plays: label it instead of "Unknown song"
      try {
        p.setActiveForLockScreen(true, { title: 'New order offer', artist: 'Fresh & Safe Rider' });
      } catch {
        // older expo-audio: card stays unlabelled
      }
    }
  } catch (e) {
    console.warn('Could not play alert sound', e);
  }
}

export function stopOfferAlert() {
  ringing = false;
  Vibration.cancel();
  try {
    player?.pause();
    player?.clearLockScreenControls();
  } catch {
    // ignore
  }
}
