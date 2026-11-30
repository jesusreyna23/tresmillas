import 'dart:convert';
import 'package:http/http.dart' as http;

const String apiKey =
    "fsq391dLACVRTOlguhJKDjVo7Bhiu7gdKBr0Dsq1l89u+zI="; // 👈 tu clave real

Future<List<dynamic>> fetchPuestos() async {
  final response = await http.get(
    Uri.parse(
      "https://api.foursquare.com/v3/places/search?query=food&near=Rioverde",
    ),
    headers: {"Authorization": apiKey, "accept": "application/json"},
  );

  if (response.statusCode == 200) {
    final data = jsonDecode(response.body);
    return data["results"];
  } else {
    throw Exception("Error al cargar datos: ${response.statusCode}");
  }
}
