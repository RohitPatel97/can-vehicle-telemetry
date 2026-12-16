/* Replay logical RX timestamps through the same state machine as firmware. */
#include "telemetry/receiver.h"
#include <inttypes.h>
#include <stdio.h>

int main(void)
{
    telemetry_receiver_t rx;
    telemetry_decoded_t decoded;
    uint32_t arrival;
    uint8_t bytes[TELEMETRY_FRAME_SIZE];
    telemetry_receiver_init(&rx, 100);
    while (scanf("%" SCNu32, &arrival) == 1) {
        for (size_t n = 0; n < sizeof(bytes); ++n)
            if (scanf("%2hhx", &bytes[n]) != 1)
                return 2;
        /* Check the gap before acceptance can clear a prior outage. */
        bool gap = telemetry_receiver_check_timeout(&rx, arrival);
        telemetry_status_t status = telemetry_receiver_process(
            &rx, bytes, sizeof(bytes), arrival, &decoded);
        printf("%s,%d,%d,%" PRIu32 "\n", telemetry_status_string(status),
               gap, status == TELEMETRY_OK ? (int)decoded.sequence : -1,
               rx.last_accepted_ms);
    }
    return feof(stdin) ? 0 : 2;
}
