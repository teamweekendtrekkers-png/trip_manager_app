import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_manager_app/models/homepage_config.dart';
import 'package:trip_manager_app/widgets/page_layout_editor.dart';

void main() {
  test('global layout round trips and rejects unsupported settings', () {
    final data = HomepageConfig.initial().toJson();
    for (final value in ['classic','cinematic']) {
      data['tripPageLayout'] = value;
      expect(HomepageConfig.parse(jsonEncode(data)).toJson()['tripPageLayout'],value);
    }
    data['tripPageLayout']='invalid';
    expect(()=>HomepageConfig.parse(jsonEncode(data)),throwsFormatException);
  });
  testWidgets('change override without changing the gallery', (tester) async {
    final trip = <String,dynamic>{'galleryImages':['a.jpg']};
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:SingleChildScrollView(child:StatefulBuilder(
      builder:(_,update)=>PageLayoutEditor(trip:trip,imageUrl:(s)=>s,onChange:(key,value){
        update((){trip[key]=value;});
      }),
    )))));
    for(final name in ['Cinematic','Classic','Website default']){
      await tester.tap(find.text(name));
      await tester.pumpAndSettle();
      expect(trip['pageLayout'],name=='Website default'?null:name.toLowerCase());
    }
    expect(trip['galleryImages'],['a.jpg']);
  });
}
