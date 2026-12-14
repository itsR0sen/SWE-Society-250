process.env.NODE_ENV ??= 'test';
process.env.PORT ??= '4000';
process.env.DATABASE_URL ??=
  'postgresql://app_user:app_user_dev_password@/sust_swe_society_test?host=/tmp/pg16_swe_test/run&port=5433';
process.env.MIGRATION_DATABASE_URL ??=
  'postgresql://postgres:postgres@/sust_swe_society_test?host=/tmp/pg16_swe_test/run&port=5433';
process.env.JWT_ACCESS_SECRET ??= 'test-jwt-access-secret-minimum-32-characters-long';
process.env.JWT_STEPUP_SECRET ??= 'test-jwt-stepup-secret-minimum-32-characters-long';
process.env.OTP_PEPPER ??= 'test-otp-pepper-minimum-32-characters-long-here';
process.env.CONCERN_PEPPER ??= 'test-concern-pepper-minimum-32-characters-long-here';
process.env.ACCESS_TOKEN_TTL_MIN ??= '15';
process.env.REFRESH_TOKEN_TTL_DAYS ??= '30';
process.env.STEPUP_TOKEN_TTL_SEC ??= '300';
process.env.CORS_ORIGINS ??= 'http://localhost:3000,http://localhost:8080';
