import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_manager_app/models/home_designer.dart';
import 'package:trip_manager_app/models/homepage_config.dart';
import 'package:trip_manager_app/services/homepage_settings_service.dart';
void main(){
 test('Explorer merges with independent website edits and rejects broken section order',(){
  final base=HomepageConfig.initial();
  final local=base.toJson()..['homeLayout']='explorer'..['explorer']=explorerDefaults();
  final remote=base.toJson()..['exploreDefaultSort']='manager';
  HomepageConfig parse(Map m)=>HomepageConfig.parse(jsonEncode(m));
  final result=HomepageSettingsService.merge(base,parse(local),parse(remote)).toJson();
  expect(result['homeLayout'],'explorer');
  expect(result['exploreDefaultSort'],'manager');
  expect(base.toJson().containsKey('homeLayout'),false);
  local['explorer']['order']=['trips','trips'];
  expect(()=>parse(local),throwsFormatException);
 });
}
