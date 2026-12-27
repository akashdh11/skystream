import 'package:skystream/features/player/data/proxy/several_reads.dart'
    show SlowWay;
import 'package:skystream/features/player/data/proxy/speed_trial.dart'
    show TrialResult;

/// What is measured at a server that slows each connection: three bring three
/// times one, and one is too little for any film of these tests.
const kSlowsEach = TrialResult(length: 1 << 40, one: 1000000, three: 3000000);

/// What nobody tells what it was told is for.
void toldNobody(Object source, SlowWay way) {}
