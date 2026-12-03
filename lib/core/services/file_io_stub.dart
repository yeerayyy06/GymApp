/// Fuera de web no hay selector de archivos del navegador: devuelve null
/// (como si el usuario hubiera cancelado).
Future<String?> pickTextFile({String accept = '.json,application/json'}) async {
  return null;
}
