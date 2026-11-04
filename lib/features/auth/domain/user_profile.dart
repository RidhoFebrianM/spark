class UserProfile {
  const UserProfile({required this.fullName, required this.roles, this.employeeCode, this.departmentName});

  final String fullName;
  final String? employeeCode;
  final String? departmentName;

  /// For showing/hiding UI only. Every permission is enforced again by the backend.
  final Set<String> roles;

  static const roleLabels = {
    'employee': 'Karyawan',
    'approver': 'Approver',
    'facility_admin': 'Admin Fasilitas',
    'catering_admin': 'Admin Konsumsi',
    'transport_admin': 'Admin Transportasi',
    'super_admin': 'Super Admin',
  };
}
