import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_manager_app/models/homepage_config.dart';
import 'package:trip_manager_app/widgets/festival_campaign_editor.dart';
void main(){
 test('campaign round trips without enabling itself',(){final data=HomepageConfig.initial().toJson();expect(data['festival']['enabled'],false);expect(HomepageConfig.parse(jsonEncode(data)).toJson()['festival'],data['festival']);});
 test('campaign rejects invalid dates and library traversal',(){for(final change in [{'image':'images/../secret'},{'endsAt':'bad'},{'delaySeconds':61},{'buttonUrl':'https://elsewhere.test'}]){final data=HomepageConfig.initial().toJson();(data['festival'] as Map).addAll(change);expect(()=>HomepageConfig.parse(jsonEncode(data)),throwsFormatException);}});
 testWidgets('campaign controls toggle locally and choose existing library picture on phone',(tester)async{tester.view.physicalSize=const Size(390,844);tester.view.devicePixelRatio=1;addTearDown(tester.view.resetPhysicalSize);addTearDown(tester.view.resetDevicePixelRatio);var value=Map<String,dynamic>.from(HomepageConfig.initial().toJson()['festival'] as Map);await tester.pumpWidget(MaterialApp(home:Scaffold(body:SingleChildScrollView(child:StatefulBuilder(builder:(context,update)=>FestivalCampaignEditor(value:value,onChanged:(next)=>update(()=>value=next),choosePhoto:()async=>'images/trips/library-photo.jpg'))))));await tester.tap(find.byType(Switch).first);await tester.pump();expect(value['enabled'],true);await tester.ensureVisible(find.text('Choose existing library picture'));await tester.tap(find.text('Choose existing library picture'));await tester.pump();expect(value['image'],'images/trips/library-photo.jpg');expect(tester.takeException(),isNull);});
}
