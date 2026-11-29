import 'update_living_request.dart' show formatApiDate;

/// Corps du `POST /api/living` (CreateLivingRequest côté back).
/// Le champ `type` choisit le record côté back (@JsonTypeInfo).
/// Pas de photo ici : elles s'ajoutent après la création (upload).
sealed class CreateLivingRequest {
  const CreateLivingRequest();

  String get name;

  Map<String, dynamic> toJson();
}

class CreateDogRequest extends CreateLivingRequest {
  @override
  final String name;
  final DateTime? birthDate;
  final String? sex;
  final double? weight;
  final String? breed;

  const CreateDogRequest({
    required this.name,
    this.birthDate,
    this.sex,
    this.weight,
    this.breed,
  });

  @override
  Map<String, dynamic> toJson() => {
    'type': 'DOG',
    'name': name,
    'birthDate': formatApiDate(birthDate),
    'sex': sex,
    'weight': weight,
    'breed': breed,
  };
}

class CreatePlantRequest extends CreateLivingRequest {
  @override
  final String name;
  final DateTime? acquisitionDate;
  final String? species;
  final int? wateringFrequencyDays;

  const CreatePlantRequest({
    required this.name,
    this.acquisitionDate,
    this.species,
    this.wateringFrequencyDays,
  });

  @override
  Map<String, dynamic> toJson() => {
    'type': 'PLANT',
    'name': name,
    'acquisitionDate': formatApiDate(acquisitionDate),
    'species': species,
    'wateringFrequencyDays': wateringFrequencyDays,
  };
}
