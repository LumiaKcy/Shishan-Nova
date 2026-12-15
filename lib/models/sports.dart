import 'models.dart';

/// 学校门户服务目录实际登记的 HTTPS 登录目标，避免旧 HTTP/IP 入口。
const sportsLoginUrl =
    'https://cas-paas.hzau.edu.cn/cas/login?service=https%3A%2F%2Ftygl.hzau.edu.cn%2F';

/// 这里只识别体育课程，不能把教务总评当作健康云体测项目成绩。
bool isSportsCourse(Score score) {
  if (score.category.contains('体育')) return true;
  return RegExp(
    r'^(大学体育|体育俱乐部|基础体育|体育康复|体育保健|体育训练|游泳|球类|篮球|足球|排球|网球|羽毛球|乒乓球|武术|太极|健美操|瑜伽|攀岩|高尔夫|定向越野|射箭|体适能)',
  ).hasMatch(score.name.trim());
}
