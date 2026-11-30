class Recomendado {
  final String nombre;
  final String imagen;
  final double rating;
  final String distancia;
  final String categoria;

  Recomendado({
    required this.nombre,
    required this.imagen,
    required this.rating,
    required this.distancia,
    required this.categoria,
  });

  factory Recomendado.fromJson(Map<String, dynamic> json) {
    return Recomendado(
      nombre: json['nombre'],
      imagen: json['imagen'],
      rating: json['rating'].toDouble(),
      distancia: json['distancia'],
      categoria: json['categoria'],
    );
  }
}
