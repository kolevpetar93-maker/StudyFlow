// Vrednosti enumov so v bazi shranjene kot besedilo iz ER diagrama
// (npr. "kolokvij"), ne kot indeks. Tako vrstni red v kodi lahko
// spremenimo, ne da bi pokvarili že shranjene podatke.

/// Vrsta obveznosti (TASK.type).
enum TaskType {
  assignment('naloga'),
  exam('izpit'),
  midterm('kolokvij');

  const TaskType(this.dbValue);
  final String dbValue;
}

/// Zahtevnost obveznosti (TASK.difficulty).
enum Difficulty {
  low('nizka'),
  medium('srednja'),
  high('visoka');

  const Difficulty(this.dbValue);
  final String dbValue;
}

/// Stanje obveznosti (TASK.status).
enum TaskStatus {
  notStarted('ni_zaceto'),
  inProgress('v_teku'),
  done('opravljeno');

  const TaskStatus(this.dbValue);
  final String dbValue;
}

/// Stanje učne seje (STUDY_SESSION.state).
enum SessionState {
  planned('nacrtovana'),
  completed('izvedena'),
  missed('izpuscena');

  const SessionState(this.dbValue);
  final String dbValue;
}
