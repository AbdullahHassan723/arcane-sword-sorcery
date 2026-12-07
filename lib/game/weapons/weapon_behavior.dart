import 'weapon_context.dart';
import 'weapon_instance.dart';

abstract interface class WeaponBehavior {
  void update(WeaponContext context, WeaponInstance weapon, double dt);
}
