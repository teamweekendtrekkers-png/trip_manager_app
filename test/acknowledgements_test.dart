import 'package:flutter_test/flutter_test.dart';
import 'package:trip_manager_app/screens/acknowledgements.dart';

void main(){
  test('shared booking, early acceptance and version changes',(){
    final rows=matchReceipts([
      {'lead_name':'Sam','phone':'+91 9999999999','party_size':2,'passenger_names':['Jo']}
    ],[
      {'name':'sam','phone':'9999999999','version':2},
      {'name':'Jo','phone':'9999999999','version':1},
      {'name':'Pat','phone':'9999999999','version':2}
    ],2);
    expect(rows.map((r)=>r['status']),['Acknowledged','Pending','Unmatched','Earlier version']);
  });
}
