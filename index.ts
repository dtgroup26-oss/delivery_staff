// Define the background location task before anything else, so Android can deliver
// locations to a headless JS runtime (app closed / screen off) — then start expo-router.
import './src/lib/location';
import 'expo-router/entry';
