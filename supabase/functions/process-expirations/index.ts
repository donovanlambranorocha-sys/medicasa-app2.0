// =============================================================================
// MEDICASA v1.1 - SUPABASE EDGE FUNCTION: process-expirations
// Procesamiento diario de vencimientos (hitos 120, 30, 7 y 0 días en America/Bogota)
// y despacho push mediante Firebase Cloud Messaging (FCM HTTP v1).
// Cumple con Secciones 6, 7 y 20 del Expediente Técnico v1.1
// =============================================================================

import { createClient } from "https://esm.sh/@supabase/supabase-js@2.45.0";

interface DueMilestoneRow {
  inventory_id: string;
  household_id: string;
  product_display_name: string;
  expiration_date: string;
  milestone_days: 120 | 30 | 7 | 0;
  notification_type: "expiration_120" | "expiration_30" | "expiration_7" | "expiration_0";
  message_body: string;
  recipient_user_id: string;
  device_token_id: string | null;
  fcm_token: string | null;
  platform: string | null;
  notifications_enabled: boolean;
  idempotency_key: string;
}

Deno.serve(async (req: Request) => {
  try {
    const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
    const fcmServerBearer = Deno.env.get("FCM_OAUTH_ACCESS_TOKEN") ?? "";
    const fcmProjectId = Deno.env.get("FCM_PROJECT_ID") ?? "";

    if (!supabaseUrl || !serviceRoleKey) {
      return new Response(
        JSON.stringify({ error: "Credenciales de entorno de Supabase no configuradas." }),
        { status: 500, headers: { "Content-Type": "application/json" } },
      );
    }

    const supabase = createClient(supabaseUrl, serviceRoleKey, {
      auth: { persistSession: false },
    });

    // 1. Consultar registros activos en hitos 120, 30, 7 y 0 días no procesados hoy
    const { data: milestones, error: queryError } = await supabase.rpc(
      "get_due_expiration_milestones",
    );

    if (queryError) {
      throw new Error(`Error consultando hitos de vencimiento: ${queryError.message}`);
    }

    const rows = (milestones ?? []) as DueMilestoneRow[];
    const results = {
      evaluated: rows.length,
      sent: 0,
      skipped_no_permission: 0,
      failed: 0,
    };

    const todayBogota = new Intl.DateTimeFormat("en-CA", {
      timeZone: "America/Bogota",
      year: "numeric",
      month: "2-digit",
      day: "2-digit",
    }).format(new Date());

    // 2. Procesar cada destinatario de forma aislada (CP20: fallos o permisos denegados
    // en un integrante no bloquean el envío a los demás integrantes del hogar)
    for (const item of rows) {
      try {
        if (!item.notifications_enabled || !item.fcm_token) {
          await supabase.from("notification_logs").upsert(
            {
              inventory_id: item.inventory_id,
              household_id: item.household_id,
              recipient_user_id: item.recipient_user_id,
              device_token_id: item.device_token_id,
              milestone_days: item.milestone_days,
              notification_type: item.notification_type,
              target_expiration_date: item.expiration_date,
              scheduled_date: todayBogota,
              delivery_status: "skipped_no_permission",
              message_body: item.message_body,
              error_message: "Permisos push desactivados o sin token activo en el dispositivo.",
              idempotency_key: item.idempotency_key,
            },
            { onConflict: "idempotency_key" },
          );
          results.skipped_no_permission++;
          continue;
        }

        // Enviar notificación push vía FCM HTTP v1
        let deliveryStatus: "sent" | "failed" = "sent";
        let errorMessage: string | null = null;

        if (fcmServerBearer && fcmProjectId) {
          const fcmResponse = await fetch(
            `https://fcm.googleapis.com/v1/projects/${fcmProjectId}/messages:send`,
            {
              method: "POST",
              headers: {
                Authorization: `Bearer ${fcmServerBearer}`,
                "Content-Type": "application/json",
              },
              body: JSON.stringify({
                message: {
                  token: item.fcm_token,
                  notification: {
                    title: "MEDICASA · Control de Vencimientos",
                    body: item.message_body,
                  },
                  data: {
                    inventory_id: item.inventory_id,
                    household_id: item.household_id,
                    milestone_days: String(item.milestone_days),
                    notification_type: item.notification_type,
                  },
                },
              }),
            },
          );

          if (!fcmResponse.ok) {
            deliveryStatus = "failed";
            errorMessage = await fcmResponse.text();
            // Si el token es inválido (UNREGISTERED), desactivar token sin bloquear a otros
            if (errorMessage.includes("UNREGISTERED") && item.device_token_id) {
              await supabase
                .from("device_tokens")
                .update({ is_active: false, updated_at: new Date().toISOString() })
                .eq("id", item.device_token_id);
            }
          }
        }

        await supabase.from("notification_logs").upsert(
          {
            inventory_id: item.inventory_id,
            household_id: item.household_id,
            recipient_user_id: item.recipient_user_id,
            device_token_id: item.device_token_id,
            milestone_days: item.milestone_days,
            notification_type: item.notification_type,
            target_expiration_date: item.expiration_date,
            scheduled_date: todayBogota,
            sent_at: deliveryStatus === "sent" ? new Date().toISOString() : null,
            delivery_status: deliveryStatus,
            message_body: item.message_body,
            error_message: errorMessage,
            idempotency_key: item.idempotency_key,
          },
          { onConflict: "idempotency_key" },
        );

        if (deliveryStatus === "sent") {
          results.sent++;
        } else {
          results.failed++;
        }
      } catch (memberErr) {
        results.failed++;
        console.error(`Error aislado para destinatario ${item.recipient_user_id}:`, memberErr);
      }
    }

    return new Response(JSON.stringify({ status: "ok", date: todayBogota, results }), {
      status: 200,
      headers: { "Content-Type": "application/json" },
    });
  } catch (err) {
    return new Response(
      JSON.stringify({ status: "error", message: err instanceof Error ? err.message : String(err) }),
      { status: 500, headers: { "Content-Type": "application/json" } },
    );
  }
});
