import '../../ui/flutter_ui.dart';
import 'mdi_icon_map.g.dart';

/// Shown for buttons without icon or with an unknown icon name.
const IconData fallbackButtonIcon = Icons.radio_button_unchecked;

/// Resolves a Home Assistant icon name (`mdi:volume-plus`, `hass:power`).
IconData resolveMdiIcon(String? name) {
  if (name == null) return fallbackButtonIcon;
  final colon = name.indexOf(':');
  final prefix = colon < 0 ? 'mdi' : name.substring(0, colon);
  if (prefix != 'mdi' && prefix != 'hass') return fallbackButtonIcon;
  final key = name.substring(colon + 1).trim().toLowerCase();
  return mdiIconMap[key] ?? fallbackButtonIcon;
}
